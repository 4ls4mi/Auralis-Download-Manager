//! The popup's download list. Never launch or foreground the app to answer it, and never pass
//! raw IPC errors (which may include local paths) or arbitrary commands back to the extension.
use mdm_ipc::browser_downloads::{QUERY, Request, Response};
use mdm_ipc::{Command, SendError};

pub(super) fn ask(
    allowed: bool,
    request: Request,
    exchange: impl FnOnce(&Command) -> Result<String, SendError>,
) -> Result<Response, &'static str> {
    if !allowed || !request.valid() {
        return Err("refused");
    }
    let cmd = Command {
        query: Some(QUERY.into()),
        browser_downloads: Some(request),
        ..Default::default()
    };
    let line = exchange(&cmd).map_err(|e| match e {
        SendError::NotRunning(_) => "not-running",
        SendError::Refused(_) => "unavailable",
    })?;
    if line.len() > 512 * 1024 {
        return Err("unavailable");
    }
    serde_json::from_str(&line).map_err(|_| "unavailable")
}

#[cfg(test)]
mod tests {
    use super::*;
    use mdm_ipc::browser_downloads::Action;

    #[test]
    fn running_only_and_no_raw_errors() {
        let list = Request::List {};
        assert_eq!(
            ask(false, list.clone(), |_| panic!()).unwrap_err(),
            "refused"
        );
        assert_eq!(
            ask(true, list.clone(), |_| Err(SendError::NotRunning(
                "private path".into()
            )))
            .unwrap_err(),
            "not-running"
        );
        assert_eq!(
            ask(true, list.clone(), |_| Ok(r#"{"error":"private"}"#.into())).unwrap_err(),
            "unavailable"
        );
        assert!(matches!(
            ask(true, list, |_| Ok(
                r#"{"state":"list","rows":[],"omitted":0}"#.into()
            )),
            Ok(Response::List { .. })
        ));
    }

    #[test]
    fn control_is_one_scoped_query() {
        for action in [Action::Pause, Action::Delete] {
            let req = Request::Control {
                id: u64::MAX.to_string(),
                action,
            };
            let response = ask(true, req.clone(), |cmd| {
                assert_eq!(cmd.query.as_deref(), Some(QUERY));
                assert_eq!(cmd.browser_downloads.as_ref(), Some(&req));
                assert!(cmd.action.is_none() && cmd.ids.is_empty() && cmd.url.is_none() && !cmd.remote);
                Ok(r#"{"state":"accepted"}"#.into())
            });
            assert!(matches!(response, Ok(Response::Accepted {})));
        }
    }
}

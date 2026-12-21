//! The browser popup's narrow view of the running app's downloads: names, progress and the
//! controls the app's own list offers. No paths, URLs, diagnostics or credentials. Removing or
//! deleting an entry is confirmed in the popup, and the app checks every action again.
use serde::{Deserialize, Serialize};

pub const QUERY: &str = "browser-downloads";
const LIMIT: usize = 100;

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(tag = "op", rename_all = "lowercase", deny_unknown_fields)]
pub enum Request {
    List {},
    Completed {},
    Control { id: String, action: Action },
}

#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Action {
    Pause,
    Resume,
    Start,
    Retry,
    /// Off the list; the downloaded file stays on disk.
    #[serde(rename = "removeFromList")]
    RemoveFromList,
    /// The app's Delete with its files: a finished file, or the data so far and its resume
    /// state, leave the disk with the entry.
    Delete,
}

impl Request {
    pub fn valid(&self) -> bool {
        match self {
            Self::List {} | Self::Completed {} => true,
            Self::Control { id, .. } => id
                .parse::<u64>()
                .is_ok_and(|n| n > 0 && n.to_string() == *id),
        }
    }
}

#[derive(Debug, Serialize, Deserialize)]
#[serde(tag = "state", rename_all = "lowercase", deny_unknown_fields)]
pub enum Response {
    List { rows: Vec<Row>, omitted: usize },
    Accepted {},
    Stale {},
}

#[derive(Debug, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Row {
    pub id: String,
    pub file: String,
    pub status: String,
    pub downloaded: u64,
    pub size: Option<u64>,
    pub action: Option<Action>,
    /// The entry can be deleted with its file or partial data.
    pub delete: bool,
}

/// Borrow only the fields needed to decide visibility and permitted actions.
pub struct Item<'a> {
    pub id: u64,
    pub file: &'a str,
    pub status: &'a str,
    pub private: bool,
    pub running: bool,
    pub startable: bool,
    pub removable: bool,
    /// Not running, and a kind of download whose files the app can delete on its own: no
    /// torrent session, remote link or saved-data check involved.
    pub deletable: bool,
    pub downloaded: u64,
    pub size: Option<u64>,
}

impl Item<'_> {
    fn visible(&self, completed: bool) -> bool {
        if self.private {
            return false;
        }
        if completed {
            return self.status == "Complete" && !self.running;
        }
        matches!(self.status, "Downloading" | "Queued" | "Stopped" | "Error")
    }

    fn action(&self) -> Option<Action> {
        match (self.status, self.running, self.startable) {
            ("Downloading", true, _) => Some(Action::Pause),
            ("Stopped", false, true) => Some(Action::Resume),
            ("Queued", false, true) => Some(Action::Start),
            ("Error", false, true) => Some(Action::Retry),
            ("Complete", false, _) if self.removable => Some(Action::RemoveFromList),
            _ => None,
        }
    }

    fn can_delete(&self) -> bool {
        self.deletable
            && !self.running
            && matches!(self.status, "Queued" | "Stopped" | "Error" | "Complete")
    }

    fn allows(&self, action: Action) -> bool {
        match action {
            Action::Delete => self.can_delete(),
            _ => self.action() == Some(action),
        }
    }
}

#[derive(Debug)]
pub enum Decision {
    Respond(Response),
    Act(&'static str, u64),
    RemoveFromList(u64),
    Delete(u64),
}

/// Called on the app thread. Recheck visibility and state on every click, including
/// when the popup still has a row that has since completed, started or become private.
pub fn decide<'a>(request: &Request, items: impl Iterator<Item = Item<'a>>) -> Decision {
    let mut rows = Vec::new();
    let mut omitted = 0;
    // Which list the request reads; a delete may come from either.
    let completed = match request {
        Request::List {} => Some(false),
        Request::Completed {} => Some(true),
        Request::Control {
            action: Action::RemoveFromList,
            ..
        } => Some(true),
        Request::Control {
            action: Action::Delete,
            ..
        } => None,
        Request::Control { .. } => Some(false),
    };
    let shown = |i: &Item| match completed {
        Some(completed) => i.visible(completed),
        None => i.visible(true) || i.visible(false),
    };
    for item in items.filter(shown) {
        if let Request::Control { id, action } = request {
            if item.id.to_string() == *id && item.allows(*action) {
                return match action {
                    Action::RemoveFromList => Decision::RemoveFromList(item.id),
                    Action::Delete => Decision::Delete(item.id),
                    Action::Pause => Decision::Act("pause", item.id),
                    Action::Resume | Action::Start | Action::Retry => {
                        Decision::Act("start", item.id)
                    }
                };
            }
            continue;
        }
        if rows.len() == LIMIT {
            omitted += 1;
            continue;
        }
        rows.push(Row {
            id: item.id.to_string(),
            file: item
                .file
                .rsplit(['/', '\\'])
                .next()
                .unwrap_or_default()
                .chars()
                .filter(|c| !c.is_control())
                .take(200)
                .collect(),
            status: item.status.to_owned(),
            downloaded: item.downloaded,
            size: item.size,
            action: item.action(),
            delete: item.can_delete(),
        });
    }
    Decision::Respond(match request {
        Request::List {} | Request::Completed {} => Response::List { rows, omitted },
        Request::Control { .. } => Response::Stale {},
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn sample(id: u64, status: &'static str) -> Item<'static> {
        Item {
            id,
            status,
            file: "local/secret/song.mp3",
            private: false,
            removable: true,
            deletable: status != "Downloading",
            running: status == "Downloading",
            startable: status != "Downloading",
            downloaded: 5,
            size: None,
        }
    }

    #[test]
    fn list_is_bounded_and_private_by_default() {
        let mut private = sample(7, "Downloading");
        private.private = true;
        let items = [
            private,
            sample(6, "Complete"),
            sample(u64::MAX, "Downloading"),
        ];
        let Decision::Respond(reply) = decide(&Request::List {}, items.into_iter()) else {
            panic!()
        };
        let json = serde_json::to_value(reply).unwrap();
        assert_eq!(json["rows"].as_array().unwrap().len(), 1);
        assert_eq!(json["rows"][0]["id"], u64::MAX.to_string());
        assert_eq!(json["rows"][0]["file"], "song.mp3");
        assert_eq!(json["rows"][0]["action"], "pause");
        assert_eq!(json["rows"][0]["delete"], false);
        let many = (1..=105).map(|id| sample(id, "Queued"));
        assert!(matches!(decide(&Request::List {}, many),
            Decision::Respond(Response::List { rows, omitted: 5 }) if rows.len() == LIMIT));
    }

    #[test]
    fn rechecks_identity_visibility_and_state() {
        for (status, action, expected) in [
            ("Downloading", Action::Pause, "pause"),
            ("Stopped", Action::Resume, "start"),
            ("Queued", Action::Start, "start"),
            ("Error", Action::Retry, "start"),
        ] {
            let request = Request::Control {
                id: "42".into(),
                action,
            };
            let run = |i| decide(&request, std::iter::once(i));
            assert!(matches!(run(sample(42, status)), Decision::Act(op, 42) if op == expected));
            let mut private = sample(42, status);
            private.private = true;
            for item in [private, sample(42, "Complete"), sample(1, status)] {
                assert!(matches!(run(item), Decision::Respond(Response::Stale {})));
            }
        }
        let resume = Request::Control {
            id: "42".into(),
            action: Action::Resume,
        };
        assert!(matches!(
            decide(&resume, [sample(42, "Queued")].into_iter()),
            Decision::Respond(Response::Stale {})
        ));
    }

    #[test]
    fn only_inactive_eligible_completed_rows_can_leave_the_list() {
        let req = Request::Control {
            id: "42".into(),
            action: Action::RemoveFromList,
        };
        let run = |i| decide(&req, std::iter::once(i));
        for status in ["Queued", "Downloading", "Stopped", "Error"] {
            assert!(matches!(
                run(sample(42, status)),
                Decision::Respond(Response::Stale {})
            ));
        }
        let complete = || sample(42, "Complete");
        for row in [
            Item {
                private: true,
                ..complete()
            },
            Item {
                running: true,
                ..complete()
            },
            Item {
                removable: false,
                ..complete()
            },
            sample(43, "Complete"),
        ] {
            assert!(matches!(run(row), Decision::Respond(Response::Stale {})));
        }
        assert!(matches!(run(complete()), Decision::RemoveFromList(42)));
        let rows = [sample(1, "Stopped"), complete()];
        assert!(matches!(decide(&Request::Completed {}, rows.into_iter()),
            Decision::Respond(Response::List { rows, .. }) if rows.len() == 1 && rows[0].action == Some(Action::RemoveFromList)));
    }

    #[test]
    fn delete_needs_an_idle_eligible_entry_in_either_list() {
        let req = Request::Control {
            id: "42".into(),
            action: Action::Delete,
        };
        let run = |i| decide(&req, std::iter::once(i));
        for status in ["Queued", "Stopped", "Error", "Complete"] {
            assert!(matches!(run(sample(42, status)), Decision::Delete(42)), "{status}");
        }
        for row in [
            sample(42, "Downloading"),
            Item {
                running: true,
                ..sample(42, "Stopped")
            },
            Item {
                deletable: false,
                ..sample(42, "Error")
            },
            Item {
                private: true,
                ..sample(42, "Complete")
            },
            sample(43, "Stopped"),
        ] {
            assert!(matches!(run(row), Decision::Respond(Response::Stale {})));
        }
        let Decision::Respond(Response::List { rows, .. }) = decide(
            &Request::List {},
            [sample(1, "Downloading"), sample(2, "Stopped")].into_iter(),
        ) else {
            panic!()
        };
        assert_eq!(rows.iter().map(|row| row.delete).collect::<Vec<_>>(), [false, true]);
    }

    #[test]
    fn no_untyped_or_unknown_commands() {
        for input in [
            r#"{"op":"control","action":"remove","id":"1"}"#,
            r#"{"op":"control","action":"cancel","id":"1"}"#,
            r#"{"op":"control","action":"pause","id":1}"#,
            r#"{"op":"control","action":"delete","id":"1","files":false}"#,
            r#"{"op":"list","url":"unexpected"}"#,
        ] {
            assert!(serde_json::from_str::<Request>(input).is_err());
        }
        for id in ["", "0", "01", "-3", "18446744073709551616"] {
            assert!(
                !Request::Control {
                    id: id.into(),
                    action: Action::Pause
                }
                .valid()
            );
        }
    }
}

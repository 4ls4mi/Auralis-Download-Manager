#include "InputActivity.h"

#include <QCoreApplication>
#include <QEvent>

InputActivity::InputActivity(std::chrono::milliseconds rest, QObject *parent) : QObject(parent)
{
    m_rest.setSingleShot(true);
    m_rest.setInterval(rest);
    connect(&m_rest, &QTimer::timeout, this, [this] {
        m_recent = false;
        emit recentChanged();
    });
    // The first window counts as a fresh start; it rests like any other without input.
    m_rest.start();
    QCoreApplication::instance()->installEventFilter(this);
}

bool InputActivity::eventFilter(QObject *watched, QEvent *event)
{
    switch (event->type()) {
    case QEvent::Enter:
    case QEvent::MouseMove:
    case QEvent::MouseButtonPress:
    case QEvent::Wheel:
    case QEvent::KeyPress:
    case QEvent::TouchBegin:
    case QEvent::TouchUpdate:
    case QEvent::TabletMove:
    case QEvent::TabletPress:
        // Windows receive the input first; the copies Qt Quick hands to items add nothing.
        if (watched->isWindowType()) {
            m_rest.start();
            if (!m_recent) {
                m_recent = true;
                emit recentChanged();
            }
        }
        break;
    default:
        break;
    }
    return QObject::eventFilter(watched, event);
}

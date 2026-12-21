#pragma once

#include <QObject>
#include <QTimer>

#include <chrono>

// Reports whether someone used Auralis recently: a pointer, touch or key event reached one of
// its windows within the rest interval. Decorative motion follows it, so an idle window stops
// drawing frames instead of animating for nobody.
class InputActivity final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool recent READ recent NOTIFY recentChanged)

public:
    explicit InputActivity(std::chrono::milliseconds rest, QObject *parent = nullptr);

    bool recent() const { return m_recent; }

signals:
    void recentChanged();

protected:
    bool eventFilter(QObject *watched, QEvent *event) override;

private:
    QTimer m_rest;
    bool m_recent = true;
};

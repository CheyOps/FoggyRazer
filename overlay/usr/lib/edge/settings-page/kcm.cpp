// Foggy Cliff Control as a page in System Settings. Passes requests from main.qml to /usr/lib/edge/control.
#include <KPluginFactory>
#include <KQuickConfigModule>
#include <QLocalSocket>

class FoggyCliff : public KQuickConfigModule
{
    Q_OBJECT
public:
    FoggyCliff(QObject *parent, const KPluginMetaData &data) : KQuickConfigModule(parent, data) { setButtons(NoAdditionalButton); }

    // one line of JSON each way; answered() gets an empty text if the service does not answer
    Q_INVOKABLE void ask(const QString &request)
    {
        auto *s = new QLocalSocket(this);
        connect(s, &QLocalSocket::connected, s, [s, request] { s->write(request.toUtf8() + '\n'); });
        connect(s, &QLocalSocket::readyRead, s, [this, s] {
            if (s->canReadLine()) {
                s->disconnect(this);
                Q_EMIT answered(QString::fromUtf8(s->readLine()));
                s->deleteLater();
            }
        });
        connect(s, &QLocalSocket::errorOccurred, this, [this, s] {
            s->disconnect(this);
            Q_EMIT answered(QString());
            s->deleteLater();
        });
        s->connectToServer(QStringLiteral("/run/edge-control.sock"));
    }
Q_SIGNALS:
    void answered(const QString &reply);
};

K_PLUGIN_CLASS_WITH_JSON(FoggyCliff, "kcm_foggycliff.json")
#include "kcm.moc"

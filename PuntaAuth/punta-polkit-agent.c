/* ============================================================================
 * Punta OS — Native Polkit Authentication Agent (punta-polkit-agent)
 * Zero GTK/Qt dependencies. Uses libpolkit-agent-1 + Punta's punta-askpass UI.
 * Allows 3rd-party Linux apps (pkexec, GParted, etc.) to authenticate natively.
 * ============================================================================ */
#define POLKIT_AGENT_I_KNOW_API_IS_SUBJECT_TO_CHANGE
#include <polkit/polkit.h>
#include <polkitagent/polkitagent.h>
#include <glib.h>
#include <gio/gio.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <signal.h>

#define PUNTA_TYPE_POLKIT_LISTENER (punta_polkit_listener_get_type())
G_DECLARE_FINAL_TYPE(PuntaPolkitListener, punta_polkit_listener, PUNTA, POLKIT_LISTENER, PolkitAgentListener)

struct _PuntaPolkitListener {
    PolkitAgentListener parent_instance;
};

G_DEFINE_TYPE(PuntaPolkitListener, punta_polkit_listener, POLKIT_AGENT_TYPE_LISTENER)

typedef struct {
    GTask *task;
    PolkitAgentSession *session;
    GCancellable *cancellable;
    gulong cancel_handler_id;
    gchar *message;
    gboolean cancelled;
} AuthRequest;

static void auth_request_free(AuthRequest *req)
{
    if (!req) return;
    if (req->cancellable && req->cancel_handler_id > 0) {
        g_cancellable_disconnect(req->cancellable, req->cancel_handler_id);
    }
    g_clear_object(&req->cancellable);
    g_clear_object(&req->session);
    g_clear_object(&req->task);
    g_free(req->message);
    g_free(req);
}

static void on_session_completed(PolkitAgentSession *session,
                                 gboolean gained_authorization,
                                 gpointer user_data)
{
    (void)session;
    AuthRequest *req = (AuthRequest *)user_data;
    if (req->cancelled) {
        g_task_return_new_error(req->task, POLKIT_ERROR, POLKIT_ERROR_CANCELLED,
                                "Authentication cancelled by user");
    } else {
        g_task_return_boolean(req->task, gained_authorization);
    }
    auth_request_free(req);
}

static void on_session_request(PolkitAgentSession *session,
                               const gchar *request,
                               gboolean echo_on,
                               gpointer user_data)
{
    (void)echo_on;
    AuthRequest *req = (AuthRequest *)user_data;
    const gchar *askpass = (access("/usr/local/bin/punta-askpass", X_OK) == 0)
                         ? "/usr/local/bin/punta-askpass"
                         : "/usr/bin/punta-askpass";
    gchar *prompt = (req->message && req->message[0])
                  ? g_strdup(req->message)
                  : g_strdup(request ? request : "Authentication required:");

    gchar *argv[] = { (gchar *)askpass, prompt, NULL };
    gchar *out = NULL;
    gint status = 1;
    GError *err = NULL;

    gboolean ok = g_spawn_sync(NULL, argv, NULL, G_SPAWN_STDERR_TO_DEV_NULL,
                               NULL, NULL, &out, NULL, &status, &err);
    g_free(prompt);
    if (err) g_error_free(err);

    if (ok && status == 0 && out) {
        size_t len = strlen(out);
        while (len > 0 && (out[len - 1] == '\n' || out[len - 1] == '\r')) {
            out[--len] = '\0';
        }
        polkit_agent_session_response(session, out);
        memset(out, 0, len);
    } else {
        req->cancelled = TRUE;
        polkit_agent_session_cancel(session);
    }
    g_free(out);
}

static void on_session_show_error(PolkitAgentSession *session, const gchar *text, gpointer user_data)
{
    (void)session; (void)user_data;
    if (text) fprintf(stderr, "punta-polkit-agent error: %s\n", text);
}

static void on_session_show_info(PolkitAgentSession *session, const gchar *text, gpointer user_data)
{
    (void)session; (void)user_data;
    if (text) fprintf(stderr, "punta-polkit-agent info: %s\n", text);
}

static void on_cancellable_cancelled(GCancellable *cancellable, gpointer user_data)
{
    (void)cancellable;
    AuthRequest *req = (AuthRequest *)user_data;
    req->cancelled = TRUE;
    if (req->session) polkit_agent_session_cancel(req->session);
}

static void punta_initiate_auth(PolkitAgentListener *listener,
                                const gchar *action_id,
                                const gchar *message,
                                const gchar *icon_name,
                                PolkitDetails *details,
                                const gchar *cookie,
                                GList *identities,
                                GCancellable *cancellable,
                                GAsyncReadyCallback callback,
                                gpointer user_data)
{
    (void)action_id; (void)icon_name; (void)details;
    GTask *task = g_task_new(listener, cancellable, callback, user_data);

    if (!identities) {
        g_task_return_new_error(task, POLKIT_ERROR, POLKIT_ERROR_FAILED, "No identities available");
        g_object_unref(task);
        return;
    }

    /* Prefer current user if listed in identities */
    uid_t my_uid = getuid();
    PolkitIdentity *chosen = POLKIT_IDENTITY(identities->data);
    for (GList *l = identities; l != NULL; l = l->next) {
        PolkitIdentity *id = POLKIT_IDENTITY(l->data);
        if (POLKIT_IS_UNIX_USER(id) &&
            (uid_t)polkit_unix_user_get_uid(POLKIT_UNIX_USER(id)) == my_uid) {
            chosen = id;
            break;
        }
    }

    AuthRequest *req = g_new0(AuthRequest, 1);
    req->task = task;
    req->message = g_strdup(message ? message : "Authentication required");
    req->session = polkit_agent_session_new(chosen, cookie);
    if (cancellable) {
        req->cancellable = g_object_ref(cancellable);
        req->cancel_handler_id = g_cancellable_connect(cancellable,
            G_CALLBACK(on_cancellable_cancelled), req, NULL);
    }

    g_signal_connect(req->session, "completed", G_CALLBACK(on_session_completed), req);
    g_signal_connect(req->session, "request", G_CALLBACK(on_session_request), req);
    g_signal_connect(req->session, "show-error", G_CALLBACK(on_session_show_error), req);
    g_signal_connect(req->session, "show-info", G_CALLBACK(on_session_show_info), req);

    polkit_agent_session_initiate(req->session);
}

static gboolean punta_initiate_auth_finish(PolkitAgentListener *listener,
                                           GAsyncResult *res,
                                           GError **error)
{
    (void)listener;
    return g_task_propagate_boolean(G_TASK(res), error);
}

static void punta_polkit_listener_init(PuntaPolkitListener *self) { (void)self; }

static void punta_polkit_listener_class_init(PuntaPolkitListenerClass *klass)
{
    PolkitAgentListenerClass *lclass = POLKIT_AGENT_LISTENER_CLASS(klass);
    lclass->initiate_authentication = punta_initiate_auth;
    lclass->initiate_authentication_finish = punta_initiate_auth_finish;
}

static GMainLoop *g_loop = NULL;
static void on_sig(int s) { (void)s; if (g_loop) g_main_loop_quit(g_loop); }

int main(void)
{
    GError *err = NULL;
    PolkitSubject *subject = polkit_unix_session_new_for_process_sync(getpid(), NULL, &err);
    if (!subject) {
        if (err) { g_error_free(err); err = NULL; }
        subject = polkit_unix_process_new_for_owner(getpid(), 0, getuid());
    }
    if (!subject) {
        fprintf(stderr, "punta-polkit-agent: failed to create subject\n");
        return 1;
    }

    PolkitAgentListener *listener = g_object_new(PUNTA_TYPE_POLKIT_LISTENER, NULL);
    gpointer reg = polkit_agent_listener_register(
        listener, POLKIT_AGENT_REGISTER_FLAGS_NONE, subject,
        "/org/punta/PolicyKit1/AuthenticationAgent", NULL, &err);
    if (!reg) {
        fprintf(stderr, "punta-polkit-agent: register failed: %s\n", err ? err->message : "unknown");
        if (err) g_error_free(err);
        g_object_unref(listener);
        g_object_unref(subject);
        return 1;
    }

    signal(SIGTERM, on_sig);
    signal(SIGINT, on_sig);

    g_loop = g_main_loop_new(NULL, FALSE);
    g_main_loop_run(g_loop);

    polkit_agent_listener_unregister(reg);
    g_main_loop_unref(g_loop);
    g_object_unref(listener);
    g_object_unref(subject);
    return 0;
}

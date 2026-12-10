#include "kine_netx.h"
#include "kine_dynlib.h"

#include <mutex>

namespace {

struct SslContext;
struct Ssl;
struct SslMethod;
struct Bio;
struct BioMethod;

constexpr int kFiletypePem = 1;
constexpr int kErrorWantRead = 2;
constexpr int kErrorWantWrite = 3;
constexpr int kErrorZeroReturn = 6;
constexpr int kBioCtrlPending = 10;
constexpr int kCtrlSetMinProtoVersion = 123;
constexpr int kCtrlSetTlsextHostname = 55;
constexpr long kTls12Version = 0x0303;
constexpr int kVerifyNone = 0;

struct OpenSsl {
    bool loaded = false;
    const SslMethod *(*TLS_server_method)() = nullptr;
    const SslMethod *(*TLS_client_method)() = nullptr;
    SslContext *(*SSL_CTX_new)(const SslMethod *) = nullptr;
    void (*SSL_CTX_free)(SslContext *) = nullptr;
    int (*SSL_CTX_use_certificate_chain_file)(SslContext *, const char *) = nullptr;
    int (*SSL_CTX_use_PrivateKey_file)(SslContext *, const char *, int) = nullptr;
    int (*SSL_CTX_check_private_key)(const SslContext *) = nullptr;
    long (*SSL_CTX_ctrl)(SslContext *, int, long, void *) = nullptr;
    void (*SSL_CTX_set_verify)(SslContext *, int, void *) = nullptr;
    Ssl *(*SSL_new)(SslContext *) = nullptr;
    void (*SSL_free)(Ssl *) = nullptr;
    void (*SSL_set_bio)(Ssl *, Bio *, Bio *) = nullptr;
    void (*SSL_set_accept_state)(Ssl *) = nullptr;
    void (*SSL_set_connect_state)(Ssl *) = nullptr;
    int (*SSL_do_handshake)(Ssl *) = nullptr;
    int (*SSL_read)(Ssl *, void *, int) = nullptr;
    int (*SSL_write)(Ssl *, const void *, int) = nullptr;
    int (*SSL_get_error)(const Ssl *, int) = nullptr;
    int (*SSL_is_init_finished)(const Ssl *) = nullptr;
    long (*SSL_ctrl)(Ssl *, int, long, void *) = nullptr;
    const BioMethod *(*BIO_s_mem)() = nullptr;
    Bio *(*BIO_new)(const BioMethod *) = nullptr;
    int (*BIO_write)(Bio *, const void *, int) = nullptr;
    int (*BIO_read)(Bio *, void *, int) = nullptr;
    long (*BIO_ctrl)(Bio *, int, long, void *) = nullptr;
    void (*ERR_clear_error)() = nullptr;
};

OpenSsl g_ssl;
std::once_flag g_ssl_once;

void load_openssl() {
    void *crypto = kine_dynlib::open_first({
#ifdef _WIN32
        "libcrypto-3-x64.dll", "libcrypto-3.dll", "libcrypto-1_1-x64.dll",
#elif defined(__APPLE__)
        "libcrypto.dylib", "libcrypto.3.dylib", "/opt/homebrew/opt/openssl@3/lib/libcrypto.3.dylib",
        "/usr/local/opt/openssl@3/lib/libcrypto.3.dylib",
#else
        "libcrypto.so", "libcrypto.so.4", "libcrypto.so.3", "libcrypto.so.1.1",
#endif
    });
    void *ssl = kine_dynlib::open_first({
#ifdef _WIN32
        "libssl-3-x64.dll", "libssl-3.dll", "libssl-1_1-x64.dll",
#elif defined(__APPLE__)
        "libssl.dylib", "libssl.3.dylib", "/opt/homebrew/opt/openssl@3/lib/libssl.3.dylib",
        "/usr/local/opt/openssl@3/lib/libssl.3.dylib",
#else
        "libssl.so", "libssl.so.4", "libssl.so.3", "libssl.so.1.1",
#endif
    });
    if (!crypto || !ssl)
        return;
    using kine_dynlib::bind;
    bool ok = true;
    ok &= bind(ssl, g_ssl.TLS_server_method, "TLS_server_method");
    ok &= bind(ssl, g_ssl.TLS_client_method, "TLS_client_method");
    ok &= bind(ssl, g_ssl.SSL_CTX_new, "SSL_CTX_new");
    ok &= bind(ssl, g_ssl.SSL_CTX_free, "SSL_CTX_free");
    ok &= bind(ssl, g_ssl.SSL_CTX_use_certificate_chain_file, "SSL_CTX_use_certificate_chain_file");
    ok &= bind(ssl, g_ssl.SSL_CTX_use_PrivateKey_file, "SSL_CTX_use_PrivateKey_file");
    ok &= bind(ssl, g_ssl.SSL_CTX_check_private_key, "SSL_CTX_check_private_key");
    ok &= bind(ssl, g_ssl.SSL_CTX_ctrl, "SSL_CTX_ctrl");
    ok &= bind(ssl, g_ssl.SSL_CTX_set_verify, "SSL_CTX_set_verify");
    ok &= bind(ssl, g_ssl.SSL_new, "SSL_new");
    ok &= bind(ssl, g_ssl.SSL_free, "SSL_free");
    ok &= bind(ssl, g_ssl.SSL_set_bio, "SSL_set_bio");
    ok &= bind(ssl, g_ssl.SSL_set_accept_state, "SSL_set_accept_state");
    ok &= bind(ssl, g_ssl.SSL_set_connect_state, "SSL_set_connect_state");
    ok &= bind(ssl, g_ssl.SSL_do_handshake, "SSL_do_handshake");
    ok &= bind(ssl, g_ssl.SSL_read, "SSL_read");
    ok &= bind(ssl, g_ssl.SSL_write, "SSL_write");
    ok &= bind(ssl, g_ssl.SSL_get_error, "SSL_get_error");
    ok &= bind(ssl, g_ssl.SSL_is_init_finished, "SSL_is_init_finished");
    ok &= bind(ssl, g_ssl.SSL_ctrl, "SSL_ctrl");
    ok &= bind(crypto, g_ssl.BIO_s_mem, "BIO_s_mem");
    ok &= bind(crypto, g_ssl.BIO_new, "BIO_new");
    ok &= bind(crypto, g_ssl.BIO_write, "BIO_write");
    ok &= bind(crypto, g_ssl.BIO_read, "BIO_read");
    ok &= bind(crypto, g_ssl.BIO_ctrl, "BIO_ctrl");
    ok &= bind(crypto, g_ssl.ERR_clear_error, "ERR_clear_error");
    g_ssl.loaded = ok;
}

bool openssl() {
    std::call_once(g_ssl_once, load_openssl);
    return g_ssl.loaded;
}

}

struct KineTlsContext {
    SslContext *context = nullptr;
    bool server = false;
};

struct KineTlsSession {
    Ssl *ssl = nullptr;
    Bio *input = nullptr;
    Bio *output = nullptr;
    bool failed = false;
    bool closed = false;
};

extern "C" bool Kine_Tls_Available(void) { return openssl(); }

static KineTlsContext *make_context(bool server) {
    if (!openssl())
        return nullptr;
    auto *method = server ? g_ssl.TLS_server_method() : g_ssl.TLS_client_method();
    SslContext *context = method ? g_ssl.SSL_CTX_new(method) : nullptr;
    if (!context)
        return nullptr;
    g_ssl.SSL_CTX_ctrl(context, kCtrlSetMinProtoVersion, kTls12Version, nullptr);
    auto *result = new KineTlsContext;
    result->context = context;
    result->server = server;
    return result;
}

extern "C" KineTlsContext *Kine_Tls_ServerContext(const char *certificate_path,
                                                  const char *key_path) {
    if (!certificate_path || !*certificate_path || !key_path || !*key_path)
        return nullptr;
    auto *context = make_context(true);
    if (!context)
        return nullptr;
    g_ssl.ERR_clear_error();
    if (g_ssl.SSL_CTX_use_certificate_chain_file(context->context, certificate_path) != 1 ||
        g_ssl.SSL_CTX_use_PrivateKey_file(context->context, key_path, kFiletypePem) != 1 ||
        g_ssl.SSL_CTX_check_private_key(context->context) != 1) {
        g_ssl.ERR_clear_error();
        Kine_Tls_ContextDestroy(context);
        return nullptr;
    }
    return context;
}

extern "C" KineTlsContext *Kine_Tls_ClientContext(void) {
    auto *context = make_context(false);
    if (context)
        g_ssl.SSL_CTX_set_verify(context->context, kVerifyNone, nullptr);
    return context;
}

extern "C" void Kine_Tls_ContextDestroy(KineTlsContext *context) {
    if (!context)
        return;
    if (context->context)
        g_ssl.SSL_CTX_free(context->context);
    delete context;
}

extern "C" KineTlsSession *Kine_Tls_SessionCreate(KineTlsContext *context,
                                                  const char *server_name) {
    if (!context || !context->context)
        return nullptr;
    Ssl *ssl = g_ssl.SSL_new(context->context);
    if (!ssl)
        return nullptr;
    Bio *input = g_ssl.BIO_new(g_ssl.BIO_s_mem());
    Bio *output = g_ssl.BIO_new(g_ssl.BIO_s_mem());
    if (!input || !output) {
        g_ssl.SSL_free(ssl);
        return nullptr;
    }
    g_ssl.SSL_set_bio(ssl, input, output);
    if (context->server) {
        g_ssl.SSL_set_accept_state(ssl);
    } else {
        if (server_name && *server_name)
            g_ssl.SSL_ctrl(ssl, kCtrlSetTlsextHostname, 0, const_cast<char *>(server_name));
        g_ssl.SSL_set_connect_state(ssl);
    }
    auto *session = new KineTlsSession;
    session->ssl = ssl;
    session->input = input;
    session->output = output;
    return session;
}

extern "C" void Kine_Tls_SessionDestroy(KineTlsSession *session) {
    if (!session)
        return;
    if (session->ssl)
        g_ssl.SSL_free(session->ssl);
    delete session;
}

static int32_t classify(KineTlsSession *session, int result) {
    const int error = g_ssl.SSL_get_error(session->ssl, result);
    if (error == kErrorWantRead || error == kErrorWantWrite)
        return 0;
    if (error == kErrorZeroReturn)
        session->closed = true;
    else
        session->failed = true;
    g_ssl.ERR_clear_error();
    return -1;
}

extern "C" int32_t Kine_Tls_Feed(KineTlsSession *session, const uint8_t *data, int32_t size) {
    if (!session || session->failed || !data || size <= 0)
        return session && !session->failed ? 0 : -1;
    return g_ssl.BIO_write(session->input, data, size);
}

extern "C" int32_t Kine_Tls_Drive(KineTlsSession *session) {
    if (!session || session->failed)
        return -1;
    if (g_ssl.SSL_is_init_finished(session->ssl))
        return 1;
    const int result = g_ssl.SSL_do_handshake(session->ssl);
    if (result == 1)
        return 1;
    return classify(session, result);
}

extern "C" int32_t Kine_Tls_Read(KineTlsSession *session, uint8_t *out, int32_t capacity) {
    if (!session || session->failed || session->closed)
        return -1;
    if (!out || capacity <= 0)
        return 0;
    const int result = g_ssl.SSL_read(session->ssl, out, capacity);
    if (result > 0)
        return result;
    return classify(session, result);
}

extern "C" int32_t Kine_Tls_Write(KineTlsSession *session, const uint8_t *data, int32_t size) {
    if (!session || session->failed || session->closed)
        return -1;
    if (!data || size <= 0)
        return 0;
    const int result = g_ssl.SSL_write(session->ssl, data, size);
    if (result > 0)
        return result;
    return classify(session, result);
}

extern "C" int32_t Kine_Tls_PendingOutput(KineTlsSession *session) {
    if (!session)
        return 0;
    return static_cast<int32_t>(g_ssl.BIO_ctrl(session->output, kBioCtrlPending, 0, nullptr));
}

extern "C" int32_t Kine_Tls_TakeOutput(KineTlsSession *session, uint8_t *out, int32_t capacity) {
    if (!session || !out || capacity <= 0)
        return 0;
    if (Kine_Tls_PendingOutput(session) <= 0)
        return 0;
    const int result = g_ssl.BIO_read(session->output, out, capacity);
    return result > 0 ? result : 0;
}

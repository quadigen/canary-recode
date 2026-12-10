#pragma once

#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct KineTlsContext KineTlsContext;
typedef struct KineTlsSession KineTlsSession;

bool Kine_Tls_Available(void);
KineTlsContext *Kine_Tls_ServerContext(const char *certificate_path, const char *key_path);
KineTlsContext *Kine_Tls_ClientContext(void);
void Kine_Tls_ContextDestroy(KineTlsContext *context);
KineTlsSession *Kine_Tls_SessionCreate(KineTlsContext *context, const char *server_name);
void Kine_Tls_SessionDestroy(KineTlsSession *session);
int32_t Kine_Tls_Feed(KineTlsSession *session, const uint8_t *data, int32_t size);
int32_t Kine_Tls_Read(KineTlsSession *session, uint8_t *out, int32_t capacity);
int32_t Kine_Tls_Write(KineTlsSession *session, const uint8_t *data, int32_t size);
int32_t Kine_Tls_PendingOutput(KineTlsSession *session);
int32_t Kine_Tls_TakeOutput(KineTlsSession *session, uint8_t *out, int32_t capacity);
int32_t Kine_Tls_Drive(KineTlsSession *session);

typedef struct KineRtcPeer KineRtcPeer;

bool Kine_Rtc_Available(void);
KineRtcPeer *Kine_Rtc_Create(const char *ice_servers, bool offerer);
void Kine_Rtc_Destroy(KineRtcPeer *peer);
int32_t Kine_Rtc_SetRemote(KineRtcPeer *peer, const char *sdp, const char *type);
int32_t Kine_Rtc_LocalDescription(KineRtcPeer *peer, char *out, int32_t capacity);
int32_t Kine_Rtc_State(KineRtcPeer *peer);
bool Kine_Rtc_Send(KineRtcPeer *peer, const uint8_t *data, int32_t size);
int32_t Kine_Rtc_MessageSize(KineRtcPeer *peer);
int32_t Kine_Rtc_Receive(KineRtcPeer *peer, uint8_t *out, int32_t capacity);
int32_t Kine_Rtc_Buffered(KineRtcPeer *peer);

#ifdef __cplusplus
}
#endif

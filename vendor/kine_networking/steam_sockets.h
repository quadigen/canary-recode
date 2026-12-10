#pragma once

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif


typedef struct KineGnsHost KineGnsHost;

typedef struct KineGnsEvent {
    int32_t type;
    uint32_t peer;
    uint8_t channel;
    uint8_t reserved[3];
    const uint8_t *data;
    uint32_t data_size;
} KineGnsEvent;

typedef struct KineGnsStatus {
    int32_t state;
    int32_t ping_ms;
    float quality_local;
    float quality_remote;
    float out_packets_per_second;
    float out_bytes_per_second;
    float in_packets_per_second;
    float in_bytes_per_second;
    int32_t send_rate_bytes_per_second;
    int32_t pending_unreliable;
    int32_t pending_reliable;
    int32_t unacked_reliable;
    int64_t queue_time_usec;
    int32_t flags;
    int32_t reserved;
} KineGnsStatus;

bool Kine_Gns_Init(void);
void Kine_Gns_Kill(void);
uint32_t Kine_Gns_TimeMs(void);


int32_t Kine_Gns_GetSendRate(KineGnsHost *host);
bool Kine_Gns_SetSendRate(KineGnsHost *host, int32_t bytes_per_second);

KineGnsHost *Kine_Gns_CreateServer(const char *address, uint16_t port, int32_t max_peers);
KineGnsHost *Kine_Gns_CreateClient(void);
uint32_t Kine_Gns_Connect(KineGnsHost *host, const char *address, uint16_t port);
bool Kine_Gns_Poll(KineGnsHost *host, KineGnsEvent *out_event);
bool Kine_Gns_Send(KineGnsHost *host, uint32_t peer, uint8_t channel,
                   const uint8_t *data, uint32_t size, bool reliable, bool unsequenced);
bool Kine_Gns_IsConnected(KineGnsHost *host, uint32_t peer);

bool Kine_Gns_IsActive(KineGnsHost *host, uint32_t peer);
void Kine_Gns_Flush(KineGnsHost *host);
void Kine_Gns_Close(KineGnsHost *host, uint32_t peer, bool immediate);
void Kine_Gns_Destroy(KineGnsHost *host);

bool Kine_Gns_GetStatus(KineGnsHost *host, uint32_t peer, KineGnsStatus *out_status);

bool Kine_Gns_SetIdentity(const char *identity);
int32_t Kine_Gns_GetIdentity(char *out, int32_t capacity);
bool Kine_Gns_SetP2PConfig(const char *stun_servers, const char *turn_servers,
                           const char *turn_users, const char *turn_passwords);
KineGnsHost *Kine_Gns_CreateServerP2P(int32_t virtual_port, int32_t max_peers);
uint32_t Kine_Gns_ConnectP2P(KineGnsHost *host, const char *remote_identity,
                             int32_t virtual_port);
int32_t Kine_Gns_PollSignal(char *peer_out, int32_t peer_capacity, uint8_t *data_out,
                            int32_t data_capacity);
bool Kine_Gns_ReceiveSignal(const uint8_t *data, uint32_t size);

#ifdef __cplusplus
}
#endif

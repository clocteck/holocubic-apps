#pragma once
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/* Client IDs belong to a module owner and protocol. Zero-initialize configs.
 * ws.open uses a PSRAM task stack; ws.open_internal explicitly requests internal RAM.
 * open copies strings and starts a connection asynchronously. Wait for
 * CONNECTED before sending. There is no auto-reconnect. After disconnection
 * close the old ID and open a new one. TLS checks the server name and uses
 * the firmware CA bundle unless a custom CA PEM was supplied.
 *
 * poll returns MODULE_ERR_NOT_FOUND when empty. Eight events per client are
 * buffered in PSRAM. Optional dropped counts discarded events since the last
 * poll. On loss discard any partially assembled message. connected returns
 * 1/0 or a negative MODULE_ERR_*. close invalidates the ID immediately and
 * defers cleanup during an outstanding operation. Sending and cleanup may
 * block on network I/O, so call them from a worker.
 */
typedef uint32_t module_ws_client_v1_t;
typedef uint32_t module_mqtt_client_v1_t;

enum {
    MODULE_NET_CLIENT_CONNECTED = 1,
    MODULE_NET_CLIENT_DISCONNECTED,
    MODULE_NET_CLIENT_DATA,
    MODULE_NET_CLIENT_ERROR,
    MODULE_NET_MQTT_SUBSCRIBED,
    MODULE_NET_MQTT_UNSUBSCRIBED,
    MODULE_NET_MQTT_PUBLISHED
};

enum {
    MODULE_WS_CONTINUATION = 0, MODULE_WS_TEXT = 1, MODULE_WS_BINARY = 2,
    MODULE_WS_CLOSE = 8, MODULE_WS_PING = 9, MODULE_WS_PONG = 10
};

/* DATA bytes contain topic_len bytes of MQTT topic (first chunk only, no
 * NUL), then data_len bytes of binary-safe payload. offset and total_len
 * refer to the MQTT message or a single WebSocket frame. For WebSocket,
 * a message ends when fin && offset + data_len == total_len. Continuation
 * and control frames preserve their wire opcodes. Ping replies are automatic.
 * status is the WS close code on disconnect, the granted QoS or 0x80 on
 * SUBSCRIBED, or a broker refusal / HTTP handshake code on ERROR when known
 * (otherwise MODULE_ERR_IO). message_id correlates MQTT acknowledgements.
 */
typedef struct {
    uint32_t kind;
    int32_t status;
    uint32_t offset, total_len;
    uint16_t topic_len, data_len, message_id;
    uint8_t opcode, fin, qos, retain, dup, session_present;
    uint8_t bytes[1024];
} module_net_client_event_v1_t;

typedef struct {
    const char *url;          /* ws:// or wss:// */
    const char *ca_pem;
    const char *subprotocol;
    const char *headers;      /* optional, each line ends in CRLF */
    uint32_t timeout_ms;      /* 0 = 10000, max 60000 */
} module_ws_config_v1_t;

typedef struct {
    const char *url;          /* mqtt:// or mqtts://, optional :port */
    const char *ca_pem;
    const char *client_id;    /* NULL uses the IDF device ID */
    const char *username;
    const char *password;
    uint32_t timeout_ms;      /* 0 = 10000, max 60000 */
    uint16_t keepalive_sec;   /* 0 = SDK default */
    uint8_t persistent;       /* 1 = resume session with explicit client_id */
    uint8_t reserved;
} module_mqtt_config_v1_t;

typedef int32_t (*module_net_client_op_v1_t)(uint32_t owner, uint32_t id);
typedef int32_t (*module_net_client_poll_v1_t)(uint32_t owner, uint32_t id, module_net_client_event_v1_t *out, uint32_t *dropped);
typedef int32_t (*module_ws_open_v1_t)(uint32_t owner, const module_ws_config_v1_t *config, module_ws_client_v1_t *out);
/* Send a complete TEXT or BINARY message. Returns MODULE_OK on success. */
typedef int32_t (*module_ws_send_v1_t)(uint32_t owner, module_ws_client_v1_t id, uint8_t opcode, const void *data, uint32_t len);
typedef int32_t (*module_mqtt_open_v1_t)(uint32_t owner, const module_mqtt_config_v1_t *config, module_mqtt_client_v1_t *out);
/* MQTT operations return a packet ID (0 for QoS 0 publish) or negative error.
 * QoS 0..2. Topic/filter up to 512 bytes. Publish up to 16 KiB, subject to
 * the 16 KiB outstanding message budget. PUBACK/PUBCOMP produce PUBLISHED. */
typedef int32_t (*module_mqtt_publish_v1_t)(uint32_t owner, module_mqtt_client_v1_t id, const char *topic,
                                            const void *data, uint32_t len, uint8_t qos, uint8_t retain);
typedef int32_t (*module_mqtt_subscribe_v1_t)(uint32_t owner, module_mqtt_client_v1_t id, const char *filter, uint8_t qos);
typedef int32_t (*module_mqtt_unsubscribe_v1_t)(uint32_t owner, module_mqtt_client_v1_t id, const char *filter);

#define MODULE_PROC_WS_OPEN_V1         0x00240001u
#define MODULE_PROC_WS_SEND_V1         0x00240002u
#define MODULE_PROC_WS_POLL_V1         0x00240003u
#define MODULE_PROC_WS_OPEN_INTERNAL_V1 0x00240006u
#define MODULE_PROC_WS_CONNECTED_V1    0x00240004u
#define MODULE_PROC_WS_CLOSE_V1        0x00240005u
#define MODULE_PROC_MQTT_OPEN_V1        0x00250001u
#define MODULE_PROC_MQTT_PUBLISH_V1     0x00250002u
#define MODULE_PROC_MQTT_SUBSCRIBE_V1   0x00250003u
#define MODULE_PROC_MQTT_UNSUBSCRIBE_V1 0x00250004u
#define MODULE_PROC_MQTT_POLL_V1        0x00250005u
#define MODULE_PROC_MQTT_CONNECTED_V1   0x00250006u
#define MODULE_PROC_MQTT_CLOSE_V1       0x00250007u

#define MODULE_NET_WS_PROCS(X) \
    X(MODULE_PROC_WS_OPEN_V1, open, module_ws_open_v1_t) \
    X(MODULE_PROC_WS_SEND_V1, send, module_ws_send_v1_t) \
    X(MODULE_PROC_WS_POLL_V1, poll, module_net_client_poll_v1_t) \
    X(MODULE_PROC_WS_CONNECTED_V1, connected, module_net_client_op_v1_t) \
    X(MODULE_PROC_WS_CLOSE_V1, close, module_net_client_op_v1_t) \
    X(MODULE_PROC_WS_OPEN_INTERNAL_V1, open_internal, module_ws_open_v1_t)

#define MODULE_NET_MQTT_PROCS(X) \
    X(MODULE_PROC_MQTT_OPEN_V1, open, module_mqtt_open_v1_t) \
    X(MODULE_PROC_MQTT_PUBLISH_V1, publish, module_mqtt_publish_v1_t) \
    X(MODULE_PROC_MQTT_SUBSCRIBE_V1, subscribe, module_mqtt_subscribe_v1_t) \
    X(MODULE_PROC_MQTT_UNSUBSCRIBE_V1, unsubscribe, module_mqtt_unsubscribe_v1_t) \
    X(MODULE_PROC_MQTT_POLL_V1, poll, module_net_client_poll_v1_t) \
    X(MODULE_PROC_MQTT_CONNECTED_V1, connected, module_net_client_op_v1_t) \
    X(MODULE_PROC_MQTT_CLOSE_V1, close, module_net_client_op_v1_t)

#ifdef __cplusplus
}
#endif

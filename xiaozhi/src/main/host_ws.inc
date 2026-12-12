/* One network worker drains Host events while Lua handles control calls.
 * Lua consumes the PSRAM FIFO in wire order so TTS boundaries stay exact. */
#define XZ_WS_RX 65u
enum { WS_TX_FAILED=1, WS_RX_FAILED, WS_RX_LOST };
#define XZ_WS_TX 33u
#define XZ_WS_TEXT_MAX 65536u
typedef struct {
    uint32_t len, started;
    uint8_t opcode, audio[XZ_MAX_OPUS_BYTES+4];
    uint8_t *text;
} xz_ws_packet;
typedef struct xz_ws {
    xz_instance_t *inst;
    uint32_t id, version, head, tail, stop, running, failed;
    xz_ws_packet tx[XZ_WS_TX];
    uint32_t rx_head, rx_tail;
    module_net_client_event_v1_t rx[XZ_WS_RX];
    uint8_t opcode;
    uint32_t used, offset, total, capacity;
    uint8_t *message;
} xz_ws;

static void xz_ws_resolve(xz_instance_t *i,uint32_t owner,module_host_resolve_v2_fn resolve,void *ctx)
{
    void *open=NULL,*send=NULL,*poll=NULL,*close=NULL;
    if(module_sdk_resolve_required_v2(resolve,ctx,MODULE_PROC_WS_OPEN_V1,&open) ||
       module_sdk_resolve_required_v2(resolve,ctx,MODULE_PROC_WS_SEND_V1,&send) ||
       module_sdk_resolve_required_v2(resolve,ctx,MODULE_PROC_WS_POLL_V1,&poll) ||
       module_sdk_resolve_required_v2(resolve,ctx,MODULE_PROC_WS_CLOSE_V1,&close))return;
    i->owner_token=owner;
    i->ws_open=(module_ws_open_v1_t)open;
    i->ws_send=(module_ws_send_v1_t)send;
    i->ws_poll=(module_net_client_poll_v1_t)poll;
    i->ws_close=(module_net_client_op_v1_t)close;
}

/* Single producer. Stop polling when full; never overwrite a queued control
 * message. The Host reports actual loss on the next poll. */
static int xz_ws_drain_host(xz_ws *w)
{
    xz_instance_t *i=w->inst;
    for(unsigned n=0;n<8;n++){
        uint32_t head=w->rx_head,next=(head+1u)%XZ_WS_RX;
        if(next==__atomic_load_n(&w->rx_tail,__ATOMIC_ACQUIRE))break;
        uint32_t lost=0;
        int rc=i->ws_poll(i->owner_token,w->id,&w->rx[head],&lost);
        if(lost)return WS_RX_LOST;
        if(rc==MODULE_ERR_NOT_FOUND)break;
        if(rc!=MODULE_OK)return WS_RX_FAILED;
        __atomic_store_n(&w->rx_head,next,__ATOMIC_RELEASE);
    }
    return 0;
}

static void xz_ws_worker(void *arg)
{
    xz_ws *w=arg;
    xz_instance_t *i=w->inst;
    const module_host_api_v2 *h=i->host;
    while(!__atomic_load_n(&w->stop,__ATOMIC_ACQUIRE)){
        int err=xz_ws_drain_host(w);
        if(err){
            __atomic_store_n(&w->failed,err,__ATOMIC_RELEASE);
            break;
        }
        uint32_t tail=w->tail;
        if(tail==__atomic_load_n(&w->head,__ATOMIC_ACQUIRE)){h->task.delay(5);continue;}
        xz_ws_packet *p=&w->tx[tail];
        if(h->time.millis()-p->started>=1500u ||
           i->ws_send(i->owner_token,w->id,p->opcode,p->text?p->text:p->audio,p->len)!=MODULE_OK){
            __atomic_store_n(&w->failed,WS_TX_FAILED,__ATOMIC_RELEASE);
            break;
        }
        free(p->text);p->text=NULL;
        __atomic_store_n(&w->tail,(tail+1)%XZ_WS_TX,__ATOMIC_RELEASE);
    }
    __atomic_store_n(&w->running,0,__ATOMIC_RELEASE);
}

static void xz_ws_close(xz_instance_t *i)
{
    xz_ws *w=i->ws;
    if(!w)return;
    i->ws=NULL;
    __atomic_store_n(&w->stop,1,__ATOMIC_RELEASE);
    /* Never delete a task inside a Host send or free its packet early. */
    while(__atomic_load_n(&w->running,__ATOMIC_ACQUIRE))i->host->task.delay(10);
    i->ws_close(i->owner_token,w->id);
    for(unsigned n=0;n<XZ_WS_TX;n++)free(w->tx[n].text);
    free(w->message);free(w);
}
static int l_ws_close(lua_State *L)
{
    xz_ws_close(instance_from_lua(L));return 0;
}
static int l_ws_open(lua_State *L)
{
    xz_instance_t *i=instance_from_lua(L);
    const module_host_api_v2 *h=i->host;
    module_ws_config_v1_t cfg={0};
    cfg.url=h->lua.checklstring(L,1,NULL);
    cfg.headers=h->lua.checklstring(L,2,NULL);
    cfg.timeout_ms=(uint32_t)h->lua.tointeger(L,4);
    xz_ws_close(i);
    xz_ws *w=calloc(1,sizeof(*w));
    if(!w)return push_error(L,h,"Host WS: PSRAM unavailable");
    w->inst=i;w->version=(uint32_t)h->lua.tointeger(L,3);
    if(i->ws_open(i->owner_token,&cfg,&w->id)!=MODULE_OK){
        free(w);return push_error(L,h,"Host WS: open failed");
    }
    i->ws=w;
    void *task=NULL;
    w->running=1;
    if(h->task.create_ex("xz-ws-io",xz_ws_worker,w,10240,2,0,
          MODULE_HEAP_PSRAM|MODULE_HEAP_8BIT,&task)!=MODULE_OK){
        w->running=0;xz_ws_close(i);return push_error(L,h,"Host WS: worker unavailable");
    }
    h->lua.pushboolean(L,1);return 1;
}
static xz_ws_packet *xz_ws_slot(xz_ws *w)
{
    if((w->head+1)%XZ_WS_TX==__atomic_load_n(&w->tail,__ATOMIC_ACQUIRE))return NULL;
    return &w->tx[w->head];
}
static void xz_ws_publish(xz_ws *w,xz_ws_packet *p)
{
    p->started=w->inst->host->time.millis();
    __atomic_store_n(&w->head,(w->head+1)%XZ_WS_TX,__ATOMIC_RELEASE);
}
static int l_ws_send(lua_State *L)
{
    xz_instance_t *i=instance_from_lua(L);
    const module_host_api_v2 *h=i->host;
    size_t n=0;
    const char *text=h->lua.checklstring(L,1,&n);
    if(!i->ws)return push_error(L,h,"not connected");
    xz_ws_packet *p=xz_ws_slot(i->ws);
    if(!p)return push_error(L,h,"send queue full");
    if(!n || n>XZ_WS_TEXT_MAX)return push_error(L,h,"Host WS: invalid text length");
    p->text=malloc(n);
    if(!p->text)return push_error(L,h,"Host WS: text allocation failed");
    memcpy(p->text,text,n);p->opcode=MODULE_WS_TEXT;p->len=n;
    xz_ws_publish(i->ws,p);
    h->lua.pushboolean(L,1);return 1;
}
static unsigned xz_ws_capture(xz_instance_t *i)
{
    xz_ws *w=i->ws;
    unsigned count=0;
    while(i->capture_queue && count<i->capture_depth){
        uint32_t tail=i->capture_tail;
        if(tail==__atomic_load_n(&i->capture_head,__ATOMIC_ACQUIRE))break;
        xz_ws_packet *p=xz_ws_slot(w);
        if(!p)break;
        unsigned len=i->capture_lens[tail],prefix=w->version==3?4:0;
        if(prefix){
            p->audio[0]=p->audio[1]=0;
            p->audio[2]=(uint8_t)(len>>8);p->audio[3]=(uint8_t)len;
        }
        memcpy(p->audio+prefix,i->capture_queue+tail*XZ_MAX_OPUS_BYTES,len);
        p->opcode=MODULE_WS_BINARY;p->len=len+prefix;
        xz_ws_publish(w,p);
        __atomic_store_n(&i->capture_tail,(tail+1)%i->capture_depth,__ATOMIC_RELEASE);
        count++;
    }
    return count;
}
static int l_ws_capture(lua_State *L)
{
    xz_instance_t *i=instance_from_lua(L);
    if(!i->ws)return push_error(L,i->host,"not connected");
    i->host->lua.pushinteger(L,xz_ws_capture(i));return 1;
}

static const char *xz_ws_audio(xz_ws *w,const uint8_t *data,unsigned n,int accept,int *kind)
{
    if(!accept)return NULL;
    if(w->version==3){
        if(n<4 || data[0]!=0 || ((unsigned)data[2]*256+data[3])!=n-4)
            return "Host WS: invalid v3 audio header";
        data+=4;n-=4;
    }
    *kind=MODULE_WS_BINARY;
    return pb_enqueue(w->inst->playback,data,n);
}

/* Host splits frames into 1024-byte events. A message may also have
 * continuation frames. Never expose partial data to Lua or the decoder. */
static const char *xz_ws_receive(xz_ws *w,const module_net_client_event_v1_t *e,
                                 int accept,int *kind)
{
    *kind=0;
    if(e->opcode>=MODULE_WS_CLOSE)return NULL;
    /* The typical single-frame Opus packet goes straight into the decoder ring. */
    if(e->opcode==MODULE_WS_BINARY && e->fin && !w->opcode && !e->offset &&
       e->total_len==e->data_len && e->data_len<=sizeof(e->bytes))
        return xz_ws_audio(w,e->bytes,e->data_len,accept,kind);
    if(!e->offset){
        if(w->offset)return "Host WS: incomplete frame";
        if(e->opcode==MODULE_WS_CONTINUATION){
            if(!w->opcode)return "Host WS: unexpected continuation";
        }else{
            if(w->opcode || (e->opcode!=MODULE_WS_BINARY && e->opcode!=MODULE_WS_TEXT))
                return "Host WS: unexpected opcode";
            w->opcode=e->opcode;w->used=0;
        }
        w->total=e->total_len;
        uint32_t limit=w->opcode==MODULE_WS_BINARY?XZ_MAX_OPUS_BYTES+4:XZ_WS_TEXT_MAX;
        if(w->total>limit-w->used)return "Host WS: message too large";
        uint32_t need=w->used+w->total;
        if(need>w->capacity){
            if(need<2048)need=2048;
            void *next=realloc(w->message,need);
            if(!next)return "Host WS: reassembly allocation failed";
            w->message=next;w->capacity=need;
        }
    }
    if(e->offset!=w->offset || e->total_len!=w->total ||
       e->data_len>sizeof(e->bytes) || e->data_len>w->total-w->offset)
        return "Host WS: invalid fragment";
    if(e->data_len)memcpy(w->message+w->used,e->bytes,e->data_len);
    w->offset+=e->data_len;w->used+=e->data_len;
    if(w->offset<w->total)return NULL;
    w->offset=0;
    if(!e->fin)return NULL;
    int opcode=w->opcode;w->opcode=0;
    if(!w->used)return NULL;
    if(opcode==MODULE_WS_TEXT){*kind=opcode;return NULL;}
    return xz_ws_audio(w,w->message,w->used,accept,kind);
}
static int l_ws_poll(lua_State *L)
{
    xz_instance_t *i=instance_from_lua(L);
    const module_host_api_v2 *h=i->host;
    xz_ws *w=i->ws;
    if(!w)return push_error(L,h,"not connected");
    uint32_t failure=__atomic_load_n(&w->failed,__ATOMIC_ACQUIRE);
    if(failure==WS_RX_LOST)return push_error(L,h,"Host WS: event overflow");
    if(failure==WS_RX_FAILED)return push_error(L,h,"Host WS: poll failed");
    if(failure==WS_TX_FAILED)return push_error(L,h,"Host WS: send failed");
    int accept=h->lua.toboolean(L,1);
    for(int n=0;n<8;n++){
        uint32_t tail=w->rx_tail;
        if(tail==__atomic_load_n(&w->rx_head,__ATOMIC_ACQUIRE))return 0;
        const module_net_client_event_v1_t *e=&w->rx[tail];
        uint32_t event=e->kind;
        int status=e->status,kind=0;
        const char *err=event==MODULE_NET_CLIENT_DATA?xz_ws_receive(w,e,accept,&kind):NULL;
        __atomic_store_n(&w->rx_tail,(tail+1u)%XZ_WS_RX,__ATOMIC_RELEASE);
        if(event==MODULE_NET_CLIENT_CONNECTED){h->lua.pushstring(L,"connected");return 1;}
        if(event!=MODULE_NET_CLIENT_DATA){
            h->lua.pushstring(L,"closed");h->lua.pushinteger(L,status);return 2;
        }
        if(err)return push_error(L,h,err);
        if(kind==MODULE_WS_TEXT){
            h->lua.pushstring(L,"text");h->lua.pushlstring(L,(const char *)w->message,w->used);return 2;
        }
        if(kind==MODULE_WS_BINARY){h->lua.pushstring(L,"audio");return 1;}
    }
    return 0;
}

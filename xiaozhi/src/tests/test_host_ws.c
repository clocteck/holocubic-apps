/* Freestanding native loopback. Compile with function sections and link
 * with dead-code elimination so no actual codec or ESP hardware is needed. */
#include "../main/xiaozhi_module.c"
void unexpected_codec_call(void){__builtin_trap();}
#define CHECK(x) do { if(!(x))return __LINE__; } while(0)
static uint8_t arena[8192];
static size_t used;
static void *alloc_test(size_t n,uint32_t caps){
    (void)caps;
    if(n>sizeof(arena)-used)return NULL;
    void *p=arena+used;used+=n;return p;
}
static void release_test(void *p){(void)p;}
static uint32_t test_ms(void){return 42;}
static xz_instance_t voice;
static playback_state pb;
static xz_ws ws;
static uint8_t packets[2*XZ_MAX_OPUS_BYTES];
static uint16_t lens[2];
static unsigned queued,sequence;
static int32_t poll_test(uint32_t owner,uint32_t id,module_net_client_event_v1_t *out,uint32_t *lost){
    if(owner!=17||id!=1)return MODULE_ERR_BAD_STATE;
    if(queued>8){*lost=queued-8;return MODULE_ERR_NOT_FOUND;}
    if(!queued)return MODULE_ERR_NOT_FOUND;
    queued--;out->status=++sequence;return MODULE_OK;
}
static int32_t send_test(uint32_t owner,uint32_t id,uint8_t op,const void *data,uint32_t len){
    if(owner!=17||id!=1||op!=MODULE_WS_BINARY||len!=1204||memcmp(data,ws.tx[0].audio,len))return MODULE_ERR_IO;
    ws.stop=1;
    return MODULE_OK;
}
int main(void){
    s_host=&s_host_store;s_host_store.time.millis=test_ms;
    s_host_store.heap.malloc=alloc_test;s_host_store.heap.free=release_test;
    voice.host=s_host;voice.owner_token=17;voice.ws=&ws;voice.ws_send=send_test;
    voice.playback=&pb;pb.running=1;pb.owner=&voice;
    voice.capture_queue=packets;voice.capture_depth=2;voice.capture_lens=lens;
    voice.capture_head=1;lens[0]=1200;
    for(int i=0;i<1200;i++)packets[i]=(uint8_t)i;
    ws.inst=&voice;ws.id=1;ws.version=3;
    CHECK(xz_ws_capture(&voice)==1 && voice.capture_tail==1);
    CHECK(ws.tx[0].len==1204 && ws.tx[0].audio[2]==4 && ws.tx[0].audio[3]==176);
    voice.ws_poll=poll_test;
    xz_ws_worker(&ws);
    CHECK(!ws.failed && ws.tail==1);
    int kind=0;
    /* Lua stalls for eight bursts, each burst still fits the Host FIFO. */
    for(unsigned n=0;n<8;n++){queued=8;CHECK(!xz_ws_drain_host(&ws)&&!queued);}
    CHECK(ws.rx_head==64);
    queued=1;CHECK(!xz_ws_drain_host(&ws)&&queued==1);
    for(unsigned n=0;n<64;n++)CHECK(ws.rx[n].status==(int)n+1);
    ws.rx_tail=64;
    CHECK(!xz_ws_drain_host(&ws)&&ws.rx_head==0&&ws.rx[64].status==65);
    queued=9;CHECK(xz_ws_drain_host(&ws)==WS_RX_LOST);
    module_net_client_event_v1_t *e=&ws.rx[0];
    e->opcode=MODULE_WS_BINARY;e->total_len=1204;e->data_len=1024;e->fin=1;
    memcpy(e->bytes,ws.tx[0].audio,1024);
    CHECK(!xz_ws_receive(&ws,e,1,&kind)&&kind==0&&!pb.head);
    e->offset=1024;e->data_len=180;memcpy(e->bytes,ws.tx[0].audio+1024,180);
    CHECK(!xz_ws_receive(&ws,e,1,&kind)&&kind==2&&pb.head==1);
    CHECK(pb.lens[0]==1200&&!memcmp(pb.large[0],packets,1200));
    CHECK(xz_ws_receive(&ws,e,1,&kind)!=NULL);
    ws.version=1;voice.capture_head=0;lens[1]=2;packets[XZ_MAX_OPUS_BYTES]=55;
    CHECK(xz_ws_capture(&voice)==1 && ws.tx[1].len==2 && ws.tx[1].audio[0]==55);
    e->offset=0;e->total_len=e->data_len=1;e->fin=0;e->bytes[0]=55;
    CHECK(!xz_ws_receive(&ws,e,1,&kind)&&!kind);
    e->opcode=MODULE_WS_CONTINUATION;e->fin=1;e->bytes[0]=99;
    CHECK(!xz_ws_receive(&ws,e,1,&kind)&&pb.lens[1]==2&&pb.packets[1][1]==99);
    e->opcode=MODULE_WS_BINARY;
    CHECK(!xz_ws_receive(&ws,e,0,&kind)&&!kind&&pb.head==2);
    CHECK(!xz_ws_receive(&ws,e,1,&kind)&&kind==2&&pb.head==3&&pb.packets[2][0]==99);
    ws.version=3;
    CHECK(xz_ws_receive(&ws,e,1,&kind)!=NULL && pb.head==3);
    for(int i=3;i<319;i++)CHECK(!pb_enqueue(&pb,packets,100));
    CHECK(pb_enqueue(&pb,packets,100)!=NULL);
    pb.tail=1;CHECK(!pb_enqueue(&pb,packets,100)&&pb.head==0);
    return 0;
}

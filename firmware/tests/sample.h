/* Made-up departures from Beijing Capital for the pictures in the documentation. Real carriers and
 * destinations, invented times, gates and states. Included after ui.c. */
static const struct { int h, m, e; const char *n, *d, *g, *t, *k, *c, *a, *sh; int s; } sample[] = {
    {13,20,0,"CA1501","SHA","C12","T3","F","Shanghai","Air China","ZH1501",ST_FINAL_CALL},
    {13,25,0,"HU7181","HAK","29","T2","B","Haikou","Hainan Airlines","",ST_BOARDING},
    {13,30,25,"CA937","LHR","E18","T3","H","London","Air China","",ST_DELAYED},
    {13,45,0,"SQ801","SIN","E21","T3","J","Singapore","Singapore Airlines","",ST_BOARDING_SOON},
    {14,5,0,"LH721","FRA","E26","T3","G","Frankfurt","Lufthansa","",ST_SCHEDULED},
    {14,20,0,"CA1831","SHA","C08","T3","F","Shanghai","Air China","",ST_CANCELLED},
    {14,35,0,"UA889","SFO","E11","T3","K","San Francisco","United Airlines","",ST_SCHEDULED},
    {14,50,0,"NH956","NRT","E15","T3","H","Tokyo Narita","All Nippon Airways","",ST_SCHEDULED},
    {15,0,15,"HU7609","SHA","31","T2","B","Shanghai","Hainan Airlines","",ST_ESTIMATED},
    {15,15,0,"CX391","HKG","E09","T3","J","Hong Kong","Cathay Pacific","",ST_SCHEDULED},
    {15,30,0,"CA1415","CTU","C31","T3","F","Chengdu","Air China","ZH1415",ST_SCHEDULED},
    {15,40,0,"EK307","DXB","E24","T3","G","Dubai","Emirates","",ST_SCHEDULED},
    {15,55,0,"TK89","IST","E30","T3","K","Istanbul","Turkish Airlines","",ST_SCHEDULED},
};
enum { SAMPLES = sizeof(sample) / sizeof(*sample) };
static void sample_board(Board *b, int count)
{
    memset(b, 0, sizeof(*b));
    b->local = 13 * 3600 + 7 * 60; b->fetched = b->local - 60; b->page_seconds = 12; b->stale_seconds = 900; b->screen_seconds = 60;
    strcpy(b->iata, "PEK"); strcpy(b->airport, "PEK"); b->count = (uint8_t)count;
    for (int i = 0; i < count; i++) {
        Flight *f = &b->flights[i]; int k = i % SAMPLES;
        f->sched = (uint32_t)(sample[k].h * 3600 + sample[k].m * 60 + i / SAMPLES * 10800);
        f->est = sample[k].e ? f->sched + (uint32_t)sample[k].e * 60 : 0; f->status = (uint8_t)(i < SAMPLES ? sample[k].s : ST_SCHEDULED);
        strcpy(f->number, sample[k].n); strcpy(f->dest, sample[k].d); strcpy(f->gate, sample[k].g); strcpy(f->term, sample[k].t); strcpy(f->desk, sample[k].k);
        strcpy(f->city, sample[k].c); strcpy(f->airline, sample[k].a); strcpy(f->share, sample[k].sh);
    }
}
/* The same board as the daemon sends it in Chinese. */
static void sample_chinese(Board *b, int count)
{
    static const char *const words[SAMPLES][2] = {{"上海虹桥","中国国际航空"},{"海口","海南航空"},{"伦敦","中国国际航空"},{"新加坡","新加坡航空"},
        {"法兰克福","汉莎航空"},{"上海虹桥","中国国际航空"},{"旧金山","美国联合航空"},{"东京成田","全日空"},{"上海虹桥","海南航空"},{"香港","国泰航空"},
        {"成都双流","中国国际航空"},{"迪拜","阿联酋航空"},{"伊斯坦布尔","土耳其航空"}};
    sample_board(b, count);
    b->flags |= BOARD_CHINESE;
    strcpy(b->airport, "北京首都 PEK");
    for (int i = 0; i < count; i++) { strcpy(b->flights[i].city, words[i % SAMPLES][0]); strcpy(b->flights[i].airline, words[i % SAMPLES][1]); }
}

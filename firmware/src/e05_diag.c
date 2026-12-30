#include "e05_diag.h"
volatile unsigned e05_diag_stage,e05_diag_pump_count;
void e05_diag_mark(unsigned stage){e05_diag_stage=stage;}

#pragma once
#include "../drv/drv.h"
typedef struct nic { char name[24]; u8 mac[6]; volatile bool irq; void (*send)(struct nic *n, const void *p, int len); int (*recv)(struct nic *n, void *b, int cap); bool (*link)(struct nic *n); u32 rx, tx, drops; void *priv; } nic_t;
nic_t *nic_find(void);                                    /* sets up the first supported adapter; NULL = none */

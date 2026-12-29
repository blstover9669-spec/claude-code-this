/* Sansas Search, the phone's own search engine. */
#pragma once
#include "web.h"
void se_load(void);                                       /* reads the index; cheap after the first time */
void se_start(const char *q);                             /* sends the crawler out for a question */
void se_stop(void);
int  se_page(const char *q, str_t *o);                    /* writes the results page as HTML; returns the number of results */
bool se_learn(const char *url, const dom_t *root);        /* adds a page to the index */
bool se_busy(char *now, int cap, int *readn);             /* is the crawler reading, where, and how many pages so far */
u32  se_version(void);                                    /* changes when something was learnt */
int  se_known(void);
bool se_allowed(const char *robots, const char *path);    /* what a site's robots.txt says about a path */
int  se_top(const char *q, int i, char *o, int cap);

#include "script.h"

/* ---- objects and garbage collection (mark and sweep; roots: stack, globals, constants) ---- */
static void *vmem(vm_t *vm, void *p, u32 old, u32 n) {
    if (vm->bytes - old + n > vm->limit) vm_error(vm, "The app uses too much memory");
    void *q = krealloc(p, n); if (!q) vm_error(vm, "Out of memory");
    vm->bytes += n - old; return q;
}
static void mark(val_t v) {
    if (v.t < V_STR || v.t > V_FN || !v.o || v.o->mark) return;
    v.o->mark = 1;
    if (v.t == V_LIST) for (int i = 0; i < v.l->n; i++) mark(v.l->v[i]);
    if (v.t == V_MAP) for (int i = 0; i < v.m->n; i++) { v.m->e[i].k->o.mark = 1; mark(v.m->e[i].v); }
}
static u32 gc_at(vm_t *vm) { return MAX(vm->bytes * 2, 1u << 20); }
static void gc(vm_t *vm) {
    for (int i = 0; i < vm->sp; i++) mark(vm->st[i]);
    for (int i = 0; i < vm->ng; i++) mark(vm->g[i]);
    for (int i = 0; i < vm->nk; i++) mark(vm->k[i]);
    for (obj_t **p = &vm->all; *p;) {
        obj_t *o = *p; if (o->mark) { o->mark = 0; p = &o->next; continue; }
        *p = o->next;
        if (o->type == V_STR) vm->bytes -= sizeof(ostr_t) + ((ostr_t *)o)->len + 1;
        else if (o->type == V_LIST) { olist_t *l = (olist_t *)o; vm->bytes -= sizeof *l + l->cap * sizeof(val_t); kfree(l->v); }
        else if (o->type == V_MAP) { omap_t *m = (omap_t *)o; vm->bytes -= sizeof *m + m->cap * sizeof(ment_t) + m->nidx * 4; kfree(m->e); kfree(m->idx); }
        else vm->bytes -= sizeof(ofn_t);
        kfree(o);
    }
}
static void *newobj(vm_t *vm, int type, u32 size) { obj_t *o = vmem(vm, NULL, 0, size); memset(o, 0, MIN(size, 64u)); o->type = (u8)type; o->next = vm->all; vm->all = o; return o; }
static u32 hash(const char *s, int n) { u32 h = 2166136261u; while (n--) h = (h ^ (u8)*s++) * 16777619u; return h; }
static ostr_t *str_new(vm_t *vm, int len) { ostr_t *s = newobj(vm, V_STR, sizeof *s + len + 1); s->len = len; s->s[len] = 0; return s; }
val_t vm_str(vm_t *vm, const char *s, int len) { if (len < 0) len = strlen(s); ostr_t *o = str_new(vm, len); memcpy(o->s, s, len); o->hash = hash(s, len); return (val_t){ .t = V_STR, .s = o }; }
val_t vm_list(vm_t *vm) { return (val_t){ .t = V_LIST, .l = newobj(vm, V_LIST, sizeof(olist_t)) }; }
val_t vm_map(vm_t *vm) { return (val_t){ .t = V_MAP, .m = newobj(vm, V_MAP, sizeof(omap_t)) }; }
void vm_push(vm_t *vm, olist_t *l, val_t v) { if (l->n == l->cap) { int c = l->cap ? l->cap * 2 : 8; l->v = vmem(vm, l->v, l->cap * sizeof v, c * sizeof v); l->cap = c; } l->v[l->n++] = v; }
static int mfind(omap_t *m, const char *k, int len, u32 h) { if (!m->nidx) return -1; for (u32 i = h & (m->nidx - 1);; i = (i + 1) & (m->nidx - 1)) { int e = m->idx[i]; if (e < 0) return -1; if (m->e[e].k->hash == h && m->e[e].k->len == len && !memcmp(m->e[e].k->s, k, len)) return e; } }
static void mindex(omap_t *m) { for (int i = 0; i < m->nidx; i++) m->idx[i] = -1; for (int i = 0; i < m->n; i++) { u32 j = m->e[i].k->hash & (m->nidx - 1); while (m->idx[j] >= 0) j = (j + 1) & (m->nidx - 1); m->idx[j] = i; } }
val_t *vm_mapget(omap_t *m, const char *k, int len) { if (len < 0) len = strlen(k); int i = mfind(m, k, len, hash(k, len)); return i < 0 ? NULL : &m->e[i].v; }
static void mset(vm_t *vm, omap_t *m, ostr_t *k, val_t v) {
    int i = mfind(m, k->s, k->len, k->hash); if (i >= 0) { m->e[i].v = v; return; }
    if (m->n == m->cap) { int c = m->cap ? m->cap * 2 : 8; m->e = vmem(vm, m->e, m->cap * sizeof(ment_t), c * sizeof(ment_t)); m->cap = c; m->idx = vmem(vm, m->idx, m->nidx * 4, c * 8); m->nidx = c * 2; mindex(m); }
    m->e[m->n] = (ment_t){ k, v }; u32 j = k->hash & (m->nidx - 1); while (m->idx[j] >= 0) j = (j + 1) & (m->nidx - 1); m->idx[j] = m->n++;
}
void vm_mapset(vm_t *vm, omap_t *m, const char *k, val_t v) { val_t s = vm_str(vm, k, -1); mset(vm, m, s.s, v); }
bool vm_mapdel(omap_t *m, const char *k, int len) { int i = mfind(m, k, len, hash(k, len)); if (i < 0) return false; memmove(m->e + i, m->e + i + 1, (m->n - i - 1) * sizeof(ment_t)); m->n--; mindex(m); return true; }

void vm_error(vm_t *vm, const char *f, ...) {
    char b[160]; va_list ap; va_start(ap, f); vsnprintf(b, sizeof b, f, ap); va_end(ap);
    int ln = vm->line && vm->pc > 0 && vm->pc <= vm->ncode ? vm->line[vm->pc - 1] : 0;
    if (ln > 0) snprintf(vm->err, sizeof vm->err, "Line %d: %s", ln, b); else strlcpy(vm->err, b, sizeof vm->err);
    if (vm->jset) __builtin_longjmp(vm->jmp, 1);
    panic("script error outside a call: %s", vm->err);
}
bool vm_truthy(val_t v) { return v.t == V_BOOL ? v.b : v.t == V_NUM ? v.n != 0 : v.t == V_STR ? v.s->len > 0 : v.t != V_NIL; }
const char *vm_text(vm_t *vm, val_t v, char *b, int cap, int *len) {
    const char *r = b;
    switch (v.t) {
    case V_NIL: r = "nil"; break; case V_BOOL: r = v.b ? "true" : "false"; break; case V_STR: *len = v.s->len; return v.s->s;
    case V_NUM: fmt_double(b, cap, fabs(v.n) < 1e15 ? round(v.n * 1e10) / 1e10 : v.n); break;
    case V_LIST: { int n = (int)strlcpy(b, "[", cap); for (int i = 0; i < v.l->n && n < cap - 40; i++) { char t[64]; int l; const char *s = v.l->v[i].t >= V_LIST ? (l = 3, "...") : vm_text(vm, v.l->v[i], t, sizeof t, &l); n += snprintf(b + n, cap - n, "%s%.*s", i ? ", " : "", MIN(l, cap - n - 8), s); n = MIN(n, cap - 1); } strlcat(b, "]", cap); break; }
    case V_MAP: r = "{map}"; break; default: r = "function";
    }
    *len = strlen(r); return r;
}
double vm_num(vm_t *vm, val_t *a, int i, int n, double def) { if (i >= n || a[i].t == V_NIL) return def; if (a[i].t == V_NUM) return a[i].n; if (a[i].t == V_BOOL) return a[i].b; vm_error(vm, "Value %d must be a number", i + 1); }

/* ---- lexer ---- */
enum { K_EOF = 256, K_NUM, K_STR, K_ID, K_VAR, K_FN, K_IF, K_ELSE, K_WHILE, K_FOR, K_IN, K_RET, K_BREAK, K_CONT, K_TRUE, K_FALSE, K_NIL, K_AND, K_OR, K_NOT, K_EQ, K_NE, K_LE, K_GE, K_RANGE, K_ADDA, K_SUBA, K_MULA, K_DIVA, K_INC, K_DEC };
typedef struct { vm_t *vm; const char *p, *e; int line; int tok, tline; bool nl; double num; str_t s; struct fstate *fs; int depth; } cc_t;
typedef struct { char name[32]; int depth; } loc_t;
typedef struct fstate { struct fstate *up; loc_t loc[100]; int nloc, maxloc, depth; struct loopst *loop; } fstate_t;
typedef struct loopst { struct loopst *up; int start, nloc; int brk[64], nbrk, cont[64], ncont; } loop_t;
static void cerr(cc_t *c, const char *f, ...) { char b[140]; va_list ap; va_start(ap, f); vsnprintf(b, sizeof b, f, ap); va_end(ap); snprintf(c->vm->err, sizeof c->vm->err, "Line %d: %s", c->tline, b); __builtin_longjmp(c->vm->jmp, 1); }
static bool idc(int ch) { return (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') || ch == '_' || (ch >= '0' && ch <= '9') || ch >= 0x80; }
static void next(cc_t *c) {
    static const struct { const char *s; int t; } kw[] = { {"var",K_VAR},{"let",K_VAR},{"fn",K_FN},{"function",K_FN},{"if",K_IF},{"else",K_ELSE},{"while",K_WHILE},{"for",K_FOR},{"in",K_IN},{"return",K_RET},{"break",K_BREAK},{"continue",K_CONT},{"true",K_TRUE},{"false",K_FALSE},{"nil",K_NIL},{"null",K_NIL},{"and",K_AND},{"or",K_OR},{"not",K_NOT} };
    c->nl = false;
    for (;;) {
        if (c->p >= c->e) { c->tok = K_EOF; c->tline = c->line; c->nl = true; return; }
        char ch = *c->p;
        if (ch == '\n') { c->line++; c->nl = true; c->p++; } else if (ch == ' ' || ch == '\t' || ch == '\r') c->p++;
        else if (ch == '#' || (ch == '/' && c->p + 1 < c->e && c->p[1] == '/')) while (c->p < c->e && *c->p != '\n') c->p++;
        else if (ch == '/' && c->p + 1 < c->e && c->p[1] == '*') { c->p += 2; while (c->p + 1 < c->e && !(c->p[0] == '*' && c->p[1] == '/')) { if (*c->p == '\n') c->line++; c->p++; } c->p += 2; }
        else break;
    }
    c->tline = c->line; u8 ch = (u8)*c->p;
    if (ch >= '0' && ch <= '9') {
        if (ch == '0' && c->p + 1 < c->e && (c->p[1] | 32) == 'x') { c->p += 2; u32 v = 0; while (c->p < c->e) { int d = *c->p | 32; d = d >= '0' && d <= '9' ? d - '0' : d >= 'a' && d <= 'f' ? d - 'a' + 10 : -1; if (d < 0) break; v = v * 16 + (u32)d; c->p++; } c->num = v; }
        else { const char *q = c->p; while (q < c->e && *q >= '0' && *q <= '9') q++; if (q + 1 < c->e && *q == '.' && q[1] != '.') { q++; while (q < c->e && *q >= '0' && *q <= '9') q++; } if (q < c->e && (*q | 32) == 'e' && q + 1 < c->e && ((q[1] >= '0' && q[1] <= '9') || ((q[1] == '-' || q[1] == '+') && q[2] >= '0' && q[2] <= '9'))) { q += 2; while (q < c->e && *q >= '0' && *q <= '9') q++; } char b[64]; int n = MIN((int)(q - c->p), 63); memcpy(b, c->p, n); b[n] = 0; c->num = strtod(b, NULL); c->p = q; }
        c->tok = K_NUM; return;
    }
    if (ch == '"' || ch == '\'') {
        c->s.len = 0; str_putn(&c->s, "", 0); c->p++;
        for (;;) {
            if (c->p >= c->e || *c->p == '\n') cerr(c, "A text is missing its closing %c", ch);
            char d = *c->p++; if (d == (char)ch) break;
            if (d == '\\' && c->p < c->e) { d = *c->p++; d = d == 'n' ? '\n' : d == 't' ? '\t' : d; } str_putc(&c->s, d);
        }
        c->tok = K_STR; return;
    }
    if (idc(ch)) { const char *q = c->p; while (c->p < c->e && idc((u8)*c->p)) c->p++; c->s.len = 0; str_putn(&c->s, q, (int)(c->p - q)); c->tok = K_ID; for (int i = 0; i < ARRAY_LEN(kw); i++) if (!strcmp(c->s.s, kw[i].s)) c->tok = kw[i].t; return; }
    static const struct { char a, b; int t; } two[] = { {'=','=',K_EQ},{'!','=',K_NE},{'<','=',K_LE},{'>','=',K_GE},{'.','.',K_RANGE},{'+','=',K_ADDA},{'-','=',K_SUBA},{'*','=',K_MULA},{'/','=',K_DIVA},{'+','+',K_INC},{'-','-',K_DEC},{'&','&',K_AND},{'|','|',K_OR} };
    if (c->p + 1 < c->e) for (int i = 0; i < ARRAY_LEN(two); i++) if (ch == (u8)two[i].a && c->p[1] == two[i].b) { c->p += 2; c->tok = two[i].t; return; }
    c->p++; c->tok = ch == '!' ? K_NOT : ch;
}

/* ---- code generation ---- */
enum { OP_CONST, OP_NIL, OP_TRUE, OP_FALSE, OP_POP, OP_DUP, OP_DUP2, OP_GETL, OP_SETL, OP_GETG, OP_SETG, OP_INDEX, OP_SETINDEX, OP_ADD, OP_SUB, OP_MUL, OP_DIV, OP_MOD, OP_NEG, OP_NOT, OP_EQ, OP_NE, OP_LT, OP_LE, OP_GT, OP_GE, OP_JMP, OP_JF, OP_JTK, OP_JFK, OP_CALL, OP_RET, OP_LIST, OP_MAP, OP_NEXT, OP_FORI, OP_NUMCHK };
static void emit(cc_t *c, int b) { vm_t *v = c->vm; if (v->ncode == v->capcode) { int n = MAX(1024, v->capcode * 2); v->code = krealloc(v->code, n); v->line = krealloc(v->line, n * sizeof(int)); v->capcode = n; if (!v->code || !v->line) cerr(c, "Out of memory"); } v->line[v->ncode] = c->tline; v->code[v->ncode++] = (u8)b; }
static void op2(cc_t *c, int op, int a) { emit(c, op); if (a > 0xFFFF) cerr(c, "The program is too large"); emit(c, a & 255); emit(c, a >> 8); }
static int jump(cc_t *c, int op) { emit(c, op); for (int i = 0; i < 4; i++) emit(c, 0); return c->vm->ncode - 4; }
static void patch(cc_t *c, int at, int to) { memcpy(c->vm->code + at, &to, 4); }
static void jump_to(cc_t *c, int op, int to) { int j = jump(c, op); patch(c, j, to); }
static int konst(cc_t *c, val_t v) { vm_t *m = c->vm; for (int i = MAX(0, m->nk - 200); i < m->nk; i++) if (m->k[i].t == v.t && ((v.t == V_NUM && m->k[i].n == v.n) || (v.t == V_STR && m->k[i].s->len == v.s->len && !memcmp(m->k[i].s->s, v.s->s, v.s->len)))) return i; if (m->nk == m->capk) { m->capk = MAX(64, m->capk * 2); m->k = krealloc(m->k, m->capk * sizeof(val_t)); if (!m->k) cerr(c, "Out of memory"); } m->k[m->nk] = v; return m->nk++; }
static int global(vm_t *vm, const char *n, bool add) {
    for (int i = 0; i < vm->ng; i++) if (!strcmp(vm->gname[i], n)) return i;
    if (!add) return -1;
    if (vm->ng == vm->capg) { vm->capg = MAX(64, vm->capg * 2); vm->g = krealloc(vm->g, vm->capg * sizeof(val_t)); vm->gname = krealloc(vm->gname, vm->capg * sizeof(char *)); }
    vm->gname[vm->ng] = kstrdup(n); vm->g[vm->ng] = (val_t){ .t = V_NATIVE, .nat = -1 }; return vm->ng++;      /* -1: used before it was given a value */
}
static int local(cc_t *c, const char *n) { if (c->fs) for (int i = c->fs->nloc - 1; i >= 0; i--) if (!strcmp(c->fs->loc[i].name, n)) return i; return -1; }
static int addlocal(cc_t *c, const char *n) { fstate_t *f = c->fs; if (f->nloc == ARRAY_LEN(f->loc)) cerr(c, "Too many variables in one function"); strlcpy(f->loc[f->nloc].name, n, 32); f->loc[f->nloc].depth = f->depth; f->nloc++; f->maxloc = MAX(f->maxloc, f->nloc); return f->nloc - 1; }
static void expect(cc_t *c, int t, const char *what) { if (c->tok != t) { if (c->tok == K_EOF) cerr(c, "%s is missing at the end of the program", what); cerr(c, "Expected %s here", what); } next(c); }
static void expr(cc_t *c, int prec); static void block(cc_t *c); static void function(cc_t *c, const char *name);
static void primary(cc_t *c) {
    if (++c->depth > 120) cerr(c, "This expression is too deep");
    switch (c->tok) {
    case K_NUM: op2(c, OP_CONST, konst(c, NUM(c->num))); next(c); break;
    case K_STR: op2(c, OP_CONST, konst(c, vm_str(c->vm, c->s.s, c->s.len))); next(c); break;
    case K_TRUE: emit(c, OP_TRUE); next(c); break; case K_FALSE: emit(c, OP_FALSE); next(c); break; case K_NIL: emit(c, OP_NIL); next(c); break;
    case K_FN: next(c); function(c, "function"); break;
    case K_NOT: next(c); expr(c, 9); emit(c, OP_NOT); break; case '-': next(c); expr(c, 9); emit(c, OP_NEG); break;
    case '(': next(c); expr(c, 0); expect(c, ')', ")"); break;
    case '[': { next(c); int n = 0; while (c->tok != ']') { expr(c, 0); n++; if (c->tok == ',') next(c); else if (c->tok != ']') cerr(c, "Expected , or ] in the list"); } next(c); op2(c, OP_LIST, n); break; }
    case '{': { next(c); int n = 0; while (c->tok != '}') { if (c->tok != K_ID && c->tok != K_STR && c->tok < K_VAR) cerr(c, "Expected a name here"); op2(c, OP_CONST, konst(c, vm_str(c->vm, c->s.s, c->s.len))); next(c); expect(c, ':', ":"); expr(c, 0); n++; if (c->tok == ',') next(c); else if (c->tok != '}') cerr(c, "Expected , or } here"); } next(c); op2(c, OP_MAP, n); break; }
    case K_ID: { char n[64]; strlcpy(n, c->s.s, sizeof n); next(c); int l = local(c, n); if (l >= 0) op2(c, OP_GETL, l); else { if (c->fs && c->fs->up) for (fstate_t *f = c->fs->up; f; f = f->up) for (int i = 0; i < f->nloc; i++) if (!strcmp(f->loc[i].name, n)) cerr(c, "%s belongs to the outer function and cannot be used here", n); op2(c, OP_GETG, global(c->vm, n, true)); } break; }
    case K_EOF: cerr(c, "The program ends too early"); break;
    default: if (c->tok < 256) cerr(c, "Did not expect %c here", c->tok); cerr(c, "Did not expect this word here");
    }
    for (;;) {                                                                          /* calls, indexes, fields */
        if (c->tok == '(' && !c->nl) { next(c); int n = 0; while (c->tok != ')') { expr(c, 0); n++; if (c->tok == ',') next(c); else if (c->tok != ')') cerr(c, "Expected , or ) here"); } next(c); emit(c, OP_CALL); emit(c, n); }
        else if (c->tok == '[' && !c->nl) { next(c); expr(c, 0); expect(c, ']', "]"); emit(c, OP_INDEX); }
        else if (c->tok == '.') { next(c); if (c->tok != K_ID && c->tok < K_VAR) cerr(c, "Expected a name after ."); op2(c, OP_CONST, konst(c, vm_str(c->vm, c->s.s, c->s.len))); next(c); emit(c, OP_INDEX); }
        else break;
    }
    c->depth--;
}
static int binop(int t, int *op) {
    switch (t) {
    case K_OR: *op = -1; return 1; case K_AND: *op = -2; return 2; case K_EQ: *op = OP_EQ; return 3; case K_NE: *op = OP_NE; return 3; case '<': *op = OP_LT; return 4; case K_LE: *op = OP_LE; return 4; case '>': *op = OP_GT; return 4; case K_GE: *op = OP_GE; return 4;
    case '+': *op = OP_ADD; return 6; case '-': *op = OP_SUB; return 6; case '*': *op = OP_MUL; return 7; case '/': *op = OP_DIV; return 7; case '%': *op = OP_MOD; return 7; default: return 0;
    }
}
static void expr(cc_t *c, int prec) {
    primary(c);
    for (int op, p; (p = binop(c->tok, &op)) > prec && !(c->nl && c->tok == '-');) {
        next(c); if (op < 0) { int j = jump(c, op == -1 ? OP_JTK : OP_JFK); emit(c, OP_POP); expr(c, p); patch(c, j, c->vm->ncode); } else { expr(c, p); emit(c, op); }
    }
}
static void enter(cc_t *c) { if (c->fs) c->fs->depth++; }
static void leave(cc_t *c) { if (c->fs) { c->fs->depth--; while (c->fs->nloc && c->fs->loc[c->fs->nloc - 1].depth > c->fs->depth) c->fs->nloc--; } }
static void setvar(cc_t *c, const char *n) { int l = local(c, n); if (l >= 0) op2(c, OP_SETL, l); else op2(c, OP_SETG, global(c->vm, n, true)); }
static void declare(cc_t *c, const char *n) { if (c->fs) op2(c, OP_SETL, addlocal(c, n)); else op2(c, OP_SETG, global(c->vm, n, true)); }
static loop_t **loops(cc_t *c) { static loop_t *top; return c->fs ? &c->fs->loop : &top; }
static void statement(cc_t *c) {
    char n[64]; int t = c->tok;
    if (t == ';') { next(c); return; }
    if (t == '{') { block(c); return; }
    if (t == K_VAR) { do { next(c); if (c->tok != K_ID) cerr(c, "Expected a name after var"); strlcpy(n, c->s.s, sizeof n); next(c); if (c->tok == '=') { next(c); expr(c, 0); } else emit(c, OP_NIL); declare(c, n); } while (c->tok == ','); return; }
    if (t == K_FN) { next(c); if (c->tok != K_ID) cerr(c, "Expected a function name"); strlcpy(n, c->s.s, sizeof n); next(c); function(c, n); declare(c, n); return; }
    if (t == K_IF) {
        next(c); expr(c, 0); int j = jump(c, OP_JF); block(c);
        if (c->tok == K_ELSE) { next(c); int e = jump(c, OP_JMP); patch(c, j, c->vm->ncode); if (c->tok == K_IF) statement(c); else block(c); patch(c, e, c->vm->ncode); } else patch(c, j, c->vm->ncode);
        return;
    }
    if (t == K_WHILE || t == K_FOR) {
        next(c); loop_t lp = { .up = *loops(c) }, **ls = loops(c); *ls = &lp; int out;
        if (t == K_WHILE) { lp.start = c->vm->ncode; expr(c, 0); out = jump(c, OP_JF); block(c); for (int i = 0; i < lp.ncont; i++) patch(c, lp.cont[i], lp.start); jump_to(c, OP_JMP, lp.start); patch(c, out, c->vm->ncode); }
        else {
            bool par = c->tok == '('; if (par) next(c); if (c->tok != K_ID) cerr(c, "Expected a name after for"); strlcpy(n, c->s.s, sizeof n); next(c); expect(c, K_IN, "in"); enter(c); char h1[40], h2[40]; static int uniq; snprintf(h1, sizeof h1, "(a%d", ++uniq); snprintf(h2, sizeof h2, "(b%d", uniq); expr(c, 0);
            if (c->tok == K_RANGE) {                                                    /* for i in a..b */
                next(c); emit(c, OP_NUMCHK); declare(c, h1); expr(c, 0); emit(c, OP_NUMCHK); declare(c, h2); if (par) expect(c, ')', ")"); emit(c, OP_NIL); declare(c, n);
#define GETV(x) do { int l_ = local(c, x); if (l_ >= 0) op2(c, OP_GETL, l_); else op2(c, OP_GETG, global(c->vm, x, true)); } while (0)
                lp.start = c->vm->ncode; GETV(h1); GETV(h2); emit(c, OP_LT); out = jump(c, OP_JF); GETV(h1); setvar(c, n); block(c);
                for (int i = 0; i < lp.ncont; i++) patch(c, lp.cont[i], c->vm->ncode);
                GETV(h1); op2(c, OP_CONST, konst(c, NUM(1))); emit(c, OP_ADD); setvar(c, h1);
            } else {                                                                    /* for v in list / map keys / text */
                declare(c, h1); op2(c, OP_CONST, konst(c, NUM(0))); declare(c, h2); if (par) expect(c, ')', ")"); emit(c, OP_NIL); declare(c, n); lp.start = c->vm->ncode; GETV(h1); GETV(h2); out = jump(c, OP_NEXT); setvar(c, n); GETV(h2); op2(c, OP_CONST, konst(c, NUM(1))); emit(c, OP_ADD); setvar(c, h2); block(c);
                for (int i = 0; i < lp.ncont; i++) patch(c, lp.cont[i], lp.start);
            }
            jump_to(c, OP_JMP, lp.start); patch(c, out, c->vm->ncode); leave(c);
        }
        for (int i = 0; i < lp.nbrk; i++) patch(c, lp.brk[i], c->vm->ncode);
        *ls = lp.up; return;
    }
    if (t == K_BREAK || t == K_CONT) { loop_t *l = *loops(c); if (!l) cerr(c, "This only works inside a loop"); next(c); int j = jump(c, OP_JMP); if (t == K_BREAK) { if (l->nbrk == 64) cerr(c, "Too many breaks"); l->brk[l->nbrk++] = j; } else { if (l->ncont == 64) cerr(c, "Too many continues"); l->cont[l->ncont++] = j; } return; }
    if (t == K_RET) { if (!c->fs) cerr(c, "return only works inside a function"); next(c); if (c->nl || c->tok == '}' || c->tok == ';') emit(c, OP_NIL); else expr(c, 0); emit(c, OP_RET); return; }
    /* assignment or expression: compile the target, then rewrite its last load if "=" follows */
    vm_t *vm = c->vm; int before = vm->ncode; primary(c); int last = vm->ncode, a = c->tok;
    if (a == '=' || (a >= K_ADDA && a <= K_DEC)) {
        int op = vm->code[last - 1]; bool idx = op == OP_INDEX && last - before > 3, var = last - before == 3 && (vm->code[before] == OP_GETL || vm->code[before] == OP_GETG);
        if (!idx && !var) cerr(c, "This cannot be given a value");
        int set = var ? vm->code[before] == OP_GETL ? OP_SETL : OP_SETG : 0, slot = var ? vm->code[before + 1] | vm->code[before + 2] << 8 : 0;
        if (idx) vm->ncode--; else if (a == '=') vm->ncode = before;
        next(c);
        if (a == '=') expr(c, 0);
        else { if (idx) { emit(c, OP_DUP2); emit(c, OP_INDEX); } if (a == K_INC || a == K_DEC) op2(c, OP_CONST, konst(c, NUM(1))); else expr(c, 0); emit(c, a == K_ADDA || a == K_INC ? OP_ADD : a == K_SUBA || a == K_DEC ? OP_SUB : a == K_MULA ? OP_MUL : OP_DIV); }
        if (idx) emit(c, OP_SETINDEX); else op2(c, set, slot);
        return;
    }
    for (int op, p; (p = binop(c->tok, &op)) > 0 && !(c->nl && c->tok == '-');) { next(c); if (op < 0) { int j = jump(c, op == -1 ? OP_JTK : OP_JFK); emit(c, OP_POP); expr(c, p); patch(c, j, vm->ncode); } else { expr(c, p); emit(c, op); } }
    emit(c, OP_POP);
}
/* one command, then a new line, a ; or the end of the block; nothing is needed after a ; or a { } block */
static void line_end(cc_t *c) {
    int t = c->tok; statement(c); if (t == ';' || t == '{' || t == K_FN || t == K_IF || t == K_WHILE || t == K_FOR) return;
    if (!c->nl && c->tok != '}' && c->tok != ';' && c->tok != K_EOF) cerr(c, "Start a new line or use ; between commands");
}
static void block(cc_t *c) { if (++c->depth > 100) cerr(c, "Too many nested blocks"); expect(c, '{', "{"); enter(c); while (c->tok != '}') { if (c->tok == K_EOF) cerr(c, "A } is missing"); line_end(c); } leave(c); next(c); c->depth--; }
static void function(cc_t *c, const char *name) {
    int over = jump(c, OP_JMP); fstate_t *fs = kzalloc(sizeof *fs); if (!fs) cerr(c, "Out of memory"); fs->up = c->fs; c->fs = fs;
    ofn_t *f = newobj(c->vm, V_FN, sizeof *f); strlcpy(f->name, name, sizeof f->name); f->pc = c->vm->ncode; int k = konst(c, (val_t){ .t = V_FN, .f = f });
    expect(c, '(', "("); while (c->tok != ')') { if (c->tok != K_ID) cerr(c, "Expected a name here"); addlocal(c, c->s.s); f->nparams++; next(c); if (c->tok == ',') next(c); else if (c->tok != ')') cerr(c, "Expected , or ) here"); } next(c);
    block(c); emit(c, OP_NIL); emit(c, OP_RET); f->nlocals = fs->maxloc; c->fs = fs->up; kfree(fs); patch(c, over, c->vm->ncode); op2(c, OP_CONST, k);
}
bool vm_compile(vm_t *vm, const char *src, int len) {
    cc_t c = { .vm = vm, .p = src, .e = src + len, .line = 1 }; bool ok = false; vm->jset = true;
    if (!__builtin_setjmp(vm->jmp)) { next(&c); while (c.tok != K_EOF) line_end(&c); emit(&c, OP_NIL); emit(&c, OP_RET); ok = true; }
    vm->jset = false; str_free(&c.s); return ok;
}

/* ---- execution ---- */
static val_t binary(vm_t *vm, int op, val_t a, val_t b) {
    if (op == OP_ADD && (a.t == V_STR || b.t == V_STR)) { char x[400], y[400]; int l, m; const char *p = vm_text(vm, a, x, sizeof x, &l), *q = vm_text(vm, b, y, sizeof y, &m); ostr_t *s = str_new(vm, l + m); memcpy(s->s, p, l); memcpy(s->s + l, q, m); s->hash = hash(s->s, l + m); return (val_t){ .t = V_STR, .s = s }; }
    if (a.t == V_STR && b.t == V_STR && op >= OP_LT) { int r = strcmp(a.s->s, b.s->s); return BOOL(op == OP_LT ? r < 0 : op == OP_LE ? r <= 0 : op == OP_GT ? r > 0 : r >= 0); }
    if (op == OP_ADD && a.t == V_LIST && b.t == V_LIST) { val_t r = vm_list(vm); vm->st[vm->sp++] = r; for (int i = 0; i < a.l->n; i++) vm_push(vm, r.l, a.l->v[i]); for (int i = 0; i < b.l->n; i++) vm_push(vm, r.l, b.l->v[i]); vm->sp--; return r; }
    if (a.t == V_BOOL) a = NUM(a.b);
    if (b.t == V_BOOL) b = NUM(b.b);
    if (a.t != V_NUM || b.t != V_NUM) { static const char *const nm[] = { "nothing (nil)", "true/false", "a number", "text", "a list", "a map", "a function", "a function" }; vm_error(vm, "Cannot calculate with %s and %s", nm[a.t], nm[b.t]); }
    switch (op) {
    case OP_ADD: return NUM(a.n + b.n); case OP_SUB: return NUM(a.n - b.n); case OP_MUL: return NUM(a.n * b.n); case OP_DIV: if (b.n == 0) vm_error(vm, "Division by zero"); return NUM(a.n / b.n);
    case OP_MOD: if (b.n == 0) vm_error(vm, "Division by zero"); return NUM(a.n - b.n * floor(a.n / b.n)); case OP_LT: return BOOL(a.n < b.n); case OP_LE: return BOOL(a.n <= b.n); case OP_GT: return BOOL(a.n > b.n); default: return BOOL(a.n >= b.n);
    }
}
static bool equal(val_t a, val_t b) { if (a.t != b.t) return false; switch (a.t) { case V_NIL: return true; case V_BOOL: return a.b == b.b; case V_NUM: return a.n == b.n; case V_STR: return a.s->len == b.s->len && !memcmp(a.s->s, b.s->s, a.s->len); case V_NATIVE: return a.nat == b.nat; default: return a.o == b.o; } }
static val_t index_get(vm_t *vm, val_t o, val_t i) {
    char t[64]; int l;
    if (o.t == V_LIST) { if (i.t == V_STR && !strcmp(i.s->s, "length")) return NUM(o.l->n); if (i.t != V_NUM) vm_error(vm, "A list position must be a number"); int k = (int)floor(i.n); if (k < 0) k += o.l->n; if (k < 0 || k >= o.l->n) vm_error(vm, "Position %d is outside the list (it has %d items)", (int)i.n, o.l->n); return o.l->v[k]; }
    if (o.t == V_MAP) { const char *s = vm_text(vm, i, t, sizeof t, &l); val_t *v = vm_mapget(o.m, s, l); return v ? *v : NIL; }
    if (o.t == V_STR) { if (i.t == V_STR && !strcmp(i.s->s, "length")) return NUM(o.s->len); if (i.t != V_NUM) vm_error(vm, "A text position must be a number"); const char *p = o.s->s, *e = p + o.s->len; for (int k = (int)i.n; k > 0 && p < e; k--) utf8_next(&p, e); if (i.n < 0 || p >= e) return vm_str(vm, "", 0); const char *q = p; utf8_next(&q, e); return vm_str(vm, p, (int)(q - p)); }
    vm_error(vm, o.t == V_NIL ? "The value before [ ] or . is nil" : "This value has no parts");
}
static void index_set(vm_t *vm, val_t o, val_t i, val_t v) {
    if (o.t == V_LIST) { if (i.t != V_NUM) vm_error(vm, "A list position must be a number"); int k = (int)floor(i.n); if (k < 0) k += o.l->n; if (k == o.l->n) { vm_push(vm, o.l, v); return; } if (k < 0 || k > o.l->n) vm_error(vm, "Position %d is outside the list (it has %d items)", (int)i.n, o.l->n); o.l->v[k] = v; return; }
    if (o.t == V_MAP) { if (i.t != V_STR) { char t[64]; int l; const char *s = vm_text(vm, i, t, sizeof t, &l); i = vm_str(vm, s, l); } mset(vm, o.m, i.s, v); return; }
    vm_error(vm, o.t == V_NIL ? "The value before [ ] or . is nil" : "This value has no parts");
}
enum { STMAX = 20000 };
static val_t run(vm_t *vm, int stopfr) {
    val_t *st = vm->st; const u8 *code = vm->code; int pc = vm->pc, sp = vm->sp, base = vm->fr[vm->nfr - 1].base;
#define SYNC() (vm->pc = pc, vm->sp = sp)
#define U16() (pc += 2, code[pc - 2] | code[pc - 1] << 8)
#define J32() (*(const int *)(code + pc))
    for (;;) {
        int op = code[pc++];
        switch (op) {
        case OP_CONST: st[sp++] = vm->k[U16()]; break; case OP_NIL: st[sp++] = NIL; break; case OP_TRUE: st[sp++] = BOOL(true); break; case OP_FALSE: st[sp++] = BOOL(false); break;
        case OP_POP: sp--; break; case OP_DUP: st[sp] = st[sp - 1]; sp++; break; case OP_DUP2: st[sp] = st[sp - 2]; st[sp + 1] = st[sp - 1]; sp += 2; break;
        case OP_GETL: st[sp++] = st[base + U16()]; break; case OP_SETL: { int s = U16(); st[base + s] = st[--sp]; break; }
        case OP_GETG: { int g = U16(); st[sp] = vm->g[g]; if (st[sp].t == V_NATIVE && st[sp].nat == -1) { SYNC(); vm_error(vm, "%s does not exist", vm->gname[g]); } sp++; break; }
        case OP_SETG: { int g = U16(); vm->g[g] = st[--sp]; break; }
        case OP_INDEX: { val_t o = st[sp - 2], i = st[sp - 1]; if (o.t == V_LIST && i.t == V_NUM) { int k = (int)i.n; if ((u32)k < (u32)o.l->n) { st[--sp - 1] = o.l->v[k]; break; } } SYNC(); val_t r = index_get(vm, o, i); st[--sp - 1] = r; break; }
        case OP_SETINDEX: SYNC(); index_set(vm, st[sp - 3], st[sp - 2], st[sp - 1]); sp -= 3; break;
        case OP_ADD: if (st[sp - 1].t == V_NUM && st[sp - 2].t == V_NUM) { sp--; st[sp - 1].n += st[sp].n; break; } goto slow; case OP_SUB: if (st[sp - 1].t == V_NUM && st[sp - 2].t == V_NUM) { sp--; st[sp - 1].n -= st[sp].n; break; } goto slow;
        case OP_MUL: if (st[sp - 1].t == V_NUM && st[sp - 2].t == V_NUM) { sp--; st[sp - 1].n *= st[sp].n; break; } goto slow; case OP_LT: if (st[sp - 1].t == V_NUM && st[sp - 2].t == V_NUM) { sp--; st[sp - 1] = BOOL(st[sp - 1].n < st[sp].n); break; } goto slow;
        case OP_DIV: case OP_MOD: case OP_LE: case OP_GT: case OP_GE: slow: { SYNC(); val_t r = binary(vm, op, st[sp - 2], st[sp - 1]); st[--sp - 1] = r; break; }
        case OP_EQ: sp--; st[sp - 1] = BOOL(equal(st[sp - 1], st[sp])); break; case OP_NE: sp--; st[sp - 1] = BOOL(!equal(st[sp - 1], st[sp])); break;
        case OP_NEG: if (st[sp - 1].t != V_NUM) { SYNC(); vm_error(vm, "- needs a number"); } st[sp - 1].n = -st[sp - 1].n; break; case OP_NOT: st[sp - 1] = BOOL(!vm_truthy(st[sp - 1])); break;
        case OP_JMP: { int t = J32(); if (t < pc && ++vm->steps % 256 == 0 && *vm->stop) { SYNC(); vm_error(vm, "stopped"); } pc = t; break; }
        case OP_JF: { int t = J32(); pc += 4; if (!vm_truthy(st[--sp])) pc = t; break; } case OP_JTK: { int t = J32(); pc += 4; if (vm_truthy(st[sp - 1])) pc = t; break; } case OP_JFK: { int t = J32(); pc += 4; if (!vm_truthy(st[sp - 1])) pc = t; break; }
        case OP_LIST: { int n = U16(); SYNC(); val_t l = vm_list(vm); st[sp] = l; vm->sp = sp + 1; for (int i = 0; i < n; i++) vm_push(vm, l.l, st[sp - n + i]); sp -= n; st[sp++] = l; break; }
        case OP_MAP: { int n = U16(); SYNC(); val_t m = vm_map(vm); st[sp] = m; vm->sp = sp + 1; for (int i = 0; i < n; i++) mset(vm, m.m, st[sp - 2 * n + 2 * i].s, st[sp - 2 * n + 2 * i + 1]); sp -= 2 * n; st[sp++] = m; break; }
        case OP_NUMCHK: if (st[sp - 1].t != V_NUM) { SYNC(); vm_error(vm, "The range a..b needs numbers"); } break;
        case OP_NEXT: {                                                                 /* container, position -> value, or jump out */
            int t = J32(); pc += 4; val_t o = st[sp - 2]; int i = (int)st[sp - 1].n; sp -= 2;
            if (o.t == V_LIST) { if (i >= o.l->n) pc = t; else st[sp++] = o.l->v[i]; } else if (o.t == V_MAP) { if (i >= o.m->n) pc = t; else st[sp++] = (val_t){ .t = V_STR, .s = o.m->e[i].k }; }
            else if (o.t == V_NUM) { if (i >= o.n) pc = t; else st[sp++] = NUM(i); } else if (o.t == V_STR) { const char *p = o.s->s, *e = p + o.s->len; for (int k = i; k > 0 && p < e; k--) utf8_next(&p, e); if (p >= e) pc = t; else { const char *q = p; utf8_next(&q, e); SYNC(); val_t r = vm_str(vm, p, (int)(q - p)); st[sp++] = r; } }
            else { SYNC(); vm_error(vm, "for needs a list, a map, a text or a range"); }
            break; }
        case OP_CALL: {
            int n = code[pc++]; val_t f = st[sp - n - 1]; SYNC();
            if (f.t == V_NATIVE) {
                const natdef_t *d = &vm->nat[f.nat]; if (n < d->min || (d->max >= 0 && n > d->max)) vm_error(vm, d->max == d->min ? "%s needs %d values, not %d" : "%s needs at least %d values, not %d", d->name, d->min, n);
                val_t r = d->fn(vm, st + sp - n, n); sp -= n + 1; st[sp++] = r;
                if (vm->bytes > vm->gc_next) { vm->sp = sp; gc(vm); vm->gc_next = gc_at(vm); }
                if (*vm->stop) vm_error(vm, "stopped");
            } else if (f.t == V_FN) {
                if (vm->nfr == ARRAY_LEN(vm->fr)) vm_error(vm, "%s calls itself too many times", f.f->name);
                if (sp + f.f->nlocals + 200 > STMAX) vm_error(vm, "The app is too deeply nested");
                for (; n < f.f->nparams; n++) st[sp++] = NIL;
                sp -= n - f.f->nparams; int b = sp - f.f->nparams; for (int i = f.f->nparams; i < f.f->nlocals; i++) st[sp++] = NIL;
                vm->fr[vm->nfr].ret = pc; vm->fr[vm->nfr].base = b; vm->fr[vm->nfr++].fn = f.f; base = b; pc = f.f->pc;
                if (vm->bytes > vm->gc_next) { vm->sp = sp; gc(vm); vm->gc_next = gc_at(vm); }
            } else vm_error(vm, "This is not a function");
            break; }
        case OP_RET: { val_t r = st[sp - 1]; vm->nfr--; sp = vm->fr[vm->nfr].base - 1; pc = vm->fr[vm->nfr].ret; if (vm->nfr == stopfr) { vm->sp = sp; vm->pc = pc; return r; } st[sp++] = r; base = vm->fr[vm->nfr - 1].base; break; }
        default: SYNC(); vm_error(vm, "internal error (op %d)", op);
        }
    }
}
static bool invoke(vm_t *vm, val_t f, int pc, val_t *a, int n, val_t *ret) {
    volatile bool ok = false; int nf = vm->nfr, sp0 = vm->sp, pc0 = vm->pc; void *save[5]; bool js = vm->jset; memcpy(save, vm->jmp, sizeof save);
    if (!__builtin_setjmp(vm->jmp)) {
        vm->jset = true; vm->st[vm->sp++] = f; int np = f.t == V_FN ? f.f->nparams : 0, nl = f.t == V_FN ? f.f->nlocals : 0, b = vm->sp;
        for (int i = 0; i < nl; i++) vm->st[vm->sp++] = i < n && i < np ? a[i] : NIL;
        vm->fr[vm->nfr].ret = pc0; vm->fr[vm->nfr].base = b; vm->fr[vm->nfr++].fn = f.t == V_FN ? f.f : NULL; vm->pc = pc; val_t r = run(vm, nf); if (ret) *ret = r; ok = true;
    }
    vm->nfr = nf; vm->sp = sp0; vm->pc = pc0; memcpy(vm->jmp, save, sizeof save); vm->jset = js; return ok;
}
bool vm_run_main(vm_t *vm) { return invoke(vm, NIL, 0, NULL, 0, NULL); }
bool vm_has(vm_t *vm, const char *fn) { int g = global(vm, fn, false); return g >= 0 && vm->g[g].t == V_FN; }
bool vm_call(vm_t *vm, const char *fn, val_t *a, int n, val_t *ret) { int g = global(vm, fn, false); if (ret) *ret = NIL; if (g < 0 || vm->g[g].t != V_FN) return true; return invoke(vm, vm->g[g], vm->g[g].f->pc, a, n, ret); }
void vm_setglobal(vm_t *vm, const char *n, val_t v) { int i = global(vm, n, true); vm->g[i] = v; }     /* global() may move the table */
vm_t *vm_new(const natdef_t *nat, int nn) {
    vm_t *vm = kzalloc(sizeof *vm); if (!vm) return NULL; static volatile bool never; vm->stop = &never; vm->limit = 48u << 20; vm->gc_next = 1u << 20; vm->nat = nat; vm->nnat = nn; vm->st = kzalloc((STMAX + 300) * sizeof(val_t)); if (!vm->st) { kfree(vm); return NULL; }
    for (int i = 0; i < nn; i++) vm_setglobal(vm, nat[i].name, (val_t){ .t = V_NATIVE, .nat = i });
    return vm;
}
void vm_free(vm_t *vm) {
    if (!vm) return;
    int ng = vm->ng; vm->sp = vm->ng = vm->nk = 0; gc(vm);                              /* no roots left: everything goes */
    for (int i = 0; i < ng; i++) kfree(vm->gname[i]);
    kfree(vm->g); kfree(vm->gname); kfree(vm->k); kfree(vm->code); kfree(vm->line); kfree(vm->st); kfree(vm);
}

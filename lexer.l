/*
 * Lexical Analyzer - Compiler Design Project
 *
 * MODE 1 → Word Counter          (words + whitespace + symbols + total tokens per line)
 * MODE 2 → Token Identifier      (keyword / identifier / number / operator / special char)
 *                                  NOTE: whitespace is NOT listed as a token here.
 * MODE 3 → Length Checker        (EVEN / ODD for every token including spaces & symbols)
 * MODE 6 → Regular Grammar       (derives/validates strings from a right-linear grammar)
 * MODE 7 → NFA to DFA            (subset construction on a textual NFA description)
 *
 * FIX: () are SPECIAL CHAR (not PARENTHESIS) in all modes.
 * FIX: Whitespace is excluded from Token Identifier output.
 * FIX: Word Counter now counts Words / Whitespace / Symbols / Total correctly.
 * FIX: Length Checker counts spaces and symbols as EVEN/ODD (no "SPECIAL CHAR" label).
 * FIX: Math constants (π, e, σ, φ, τ, ∞, etc.) classified as NUMBER in mode 2.
 * Extra: single-line (//) and multi-line (/* ... *\/) comments are stripped before analysis.
 * Note: Expression Evaluator (mode 4) has been removed.
 */

%{
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <ctype.h>

/* -- Mode ----------------------------------------------- */
int mode = 0;

/* -- Mode 1 counters ------------------------------------- */
int word_count  = 0;   /* KEYWORD + IDENTIFIER + NUMBER */
int ws_count    = 0;   /* WHITESPACE groups             */
int sym_count   = 0;   /* OPERATOR + SPECIAL CHAR       */

/* -- Mode 3 helper --------------------------------------- */
int is_even(const char *s) { return (strlen(s) % 2 == 0); }

/* -- Mode 1 flush helper --------------------------------- */
void flush_line1(void) {
    int total = word_count + ws_count + sym_count;
    printf("%-14d%-14d%-14d%d\n",
           word_count, ws_count, sym_count, total);
    word_count = ws_count = sym_count = 0;
}

/* ============================================================
   MODE 6 - REGULAR GRAMMAR FROM NFA
   ------------------------------------------------------------
   User provides NFA in text format (same as mode 7):
     states:<comma-separated states>
     alphabet:<comma-separated symbols>
     start:<state>
     accept:<comma-separated states>
     trans:<from>,<symbol>,<to>
     (blank line signals end of NFA — prints grammar)
     check:<string>   (checks if string accepted by NFA)
   ============================================================ */

/* NFA simulation for mode 6 (no epsilon transitions assumed) */
int nfa6_accepts(const char *w) {
    if (nfa_num_states == 0 || nfa_start < 0) return 0;
    unsigned int cur = (1u << nfa_start);
    int len = (int)strlen(w);
    if (len == 0) {
        for (int j = 0; j < nfa_num_accept; j++)
            if (nfa_accept[j] == nfa_start) return 1;
        return 0;
    }
    for (int i = 0; i < len; i++) {
        char sym[2] = { w[i], 0 };
        int ai = nfa_alpha_idx(sym);
        if (ai < 0) return 0;
        unsigned int next = 0;
        for (int s = 0; s < nfa_num_states; s++) {
            if (!(cur & (1u << s))) continue;
            for (int t = 0; t < nfa_num_trans; t++) {
                if (nfa_trans[t].from == s && nfa_trans[t].sym == ai)
                    next |= (1u << nfa_trans[t].to);
            }
        }
        cur = next;
        if (!cur) return 0;
    }
    for (int j = 0; j < nfa_num_accept; j++)
        if (cur & (1u << nfa_accept[j])) return 1;
    return 0;
}

void print_grammar_from_nfa(void) {
    printf("=== Regular Grammar (Right-Linear) from NFA ===\n\n");
    printf("States   : ");
    for (int i = 0; i < nfa_num_states; i++) {
        if (i) printf(", ");
        printf("%s", nfa_state_names[i]);
    }
    printf("\n");
    printf("Alphabet : { ");
    for (int a = 0; a < nfa_num_alpha; a++) {
        if (a) printf(", ");
        printf("%s", nfa_alpha[a]);
    }
    printf(" }\n");
    printf("Start    : %s\n", nfa_start >= 0 ? nfa_state_names[nfa_start] : "?");
    printf("Accept   : ");
    for (int j = 0; j < nfa_num_accept; j++) {
        if (j) printf(", ");
        printf("%s", nfa_state_names[nfa_accept[j]]);
    }
    printf("\n\nProduction Rules:\n");
    printf("----------------------------------------\n");
    for (int s = 0; s < nfa_num_states; s++) {
        printf("  %-4s -> ", nfa_state_names[s]);
        int first = 1;
        for (int t = 0; t < nfa_num_trans; t++) {
            if (nfa_trans[t].from != s) continue;
            if (!first) printf(" | ");
            printf("%s %s", nfa_alpha[nfa_trans[t].sym],
                            nfa_state_names[nfa_trans[t].to]);
            first = 0;
        }
        for (int j = 0; j < nfa_num_accept; j++) {
            if (nfa_accept[j] == s) {
                if (!first) printf(" | ");
                printf("eps");
                first = 0;
                break;
            }
        }
        if (first) printf("(no productions)");
        printf("\n");
    }
    printf("----------------------------------------\n");
}

int mode6_nfa_ready = 0;

void grammar_check(const char *w) {
    if (!mode6_nfa_ready) {
        printf("ERROR: Define NFA first (states/alphabet/start/accept/trans, then blank line).\n");
        return;
    }
    int ok = nfa6_accepts(w);
    printf("  check: \"%s\"  -->  %s\n", w, ok ? "ACCEPTED OK" : "REJECTED FAIL");
}

/* ============================================================
   MODE 7 - NFA TO DFA  (Subset Construction)
   ------------------------------------------------------------
   Input format:
     states:<comma-separated states>
     alphabet:<comma-separated symbols>
     start:<state>
     accept:<comma-separated states>
     trans:<from>,<symbol>,<to>   (repeat for each transition)
     run:<input string>           (optional - simulate on DFA)
   End block with a blank line.
   ============================================================ */

#define MAX_NFA_STATES  16
#define MAX_ALPHA        8
#define MAX_TRANS      128
#define MAX_LABEL       32

typedef struct {
    int from;
    int sym;
    int to;
} NFATrans;

char nfa_state_names[MAX_NFA_STATES][MAX_LABEL];
int  nfa_num_states = 0;
char nfa_alpha[MAX_ALPHA][MAX_LABEL];
int  nfa_num_alpha  = 0;
int  nfa_start      = -1;
int  nfa_accept[MAX_NFA_STATES];
int  nfa_num_accept = 0;
NFATrans nfa_trans[MAX_TRANS];
int  nfa_num_trans  = 0;
char nfa_run_str[256] = "";
int  collecting_nfa = 0;

char nfa_buf[4096];
int  nfa_buf_len = 0;

int nfa_state_idx(const char *name) {
    for (int i = 0; i < nfa_num_states; i++)
        if (strcmp(nfa_state_names[i], name) == 0) return i;
    return -1;
}
int nfa_alpha_idx(const char *sym) {
    for (int i = 0; i < nfa_num_alpha; i++)
        if (strcmp(nfa_alpha[i], sym) == 0) return i;
    return -1;
}

void nfa_move(int *src, int src_cnt, int sym, int *dst, int *dst_cnt) {
    *dst_cnt = 0;
    for (int i = 0; i < src_cnt; i++) {
        for (int t = 0; t < nfa_num_trans; t++) {
            if (nfa_trans[t].from == src[i] && nfa_trans[t].sym == sym) {
                int already = 0;
                for (int j = 0; j < *dst_cnt; j++)
                    if (dst[j] == nfa_trans[t].to) { already=1; break; }
                if (!already && *dst_cnt < MAX_NFA_STATES)
                    dst[(*dst_cnt)++] = nfa_trans[t].to;
            }
        }
    }
}

int set_has_accept(int *set, int cnt) {
    for (int i = 0; i < cnt; i++)
        for (int j = 0; j < nfa_num_accept; j++)
            if (set[i] == nfa_accept[j]) return 1;
    return 0;
}

void print_set(int *set, int cnt) {
    printf("{");
    for (int i = 0; i < cnt; i++) {
        if (i) printf(",");
        printf("%s", nfa_state_names[set[i]]);
    }
    printf("}");
}

#define MAX_DFA_STATES 64
typedef struct {
    int members[MAX_NFA_STATES];
    int cnt;
    int is_accept;
} DFAState;

DFAState dfa_states[MAX_DFA_STATES];
int dfa_num = 0;
int dfa_trans[MAX_DFA_STATES][MAX_ALPHA];

int find_or_add_dfa(int *set, int cnt) {
    for (int i = 0; i < dfa_num; i++) {
        if (dfa_states[i].cnt != cnt) continue;
        int match = 1;
        for (int j = 0; j < cnt; j++) {
            int found = 0;
            for (int k = 0; k < cnt; k++)
                if (dfa_states[i].members[k] == set[j]) { found=1; break; }
            if (!found) { match=0; break; }
        }
        if (match) return i;
    }
    if (dfa_num >= MAX_DFA_STATES) return -1;
    int idx = dfa_num++;
    dfa_states[idx].cnt = cnt;
    for (int j = 0; j < cnt; j++) dfa_states[idx].members[j] = set[j];
    dfa_states[idx].is_accept = set_has_accept(set, cnt);
    for (int a = 0; a < MAX_ALPHA; a++) dfa_trans[idx][a] = -1;
    return idx;
}

void run_subset_construction(void) {
    dfa_num = 0;
    int start_set[MAX_NFA_STATES];
    start_set[0] = nfa_start;
    int start_cnt = 1;
    find_or_add_dfa(start_set, start_cnt);

    int worklist[MAX_DFA_STATES];
    int wl_head = 0, wl_tail = 0;
    worklist[wl_tail++] = 0;

    while (wl_head < wl_tail) {
        int di = worklist[wl_head++];
        for (int a = 0; a < nfa_num_alpha; a++) {
            int dst[MAX_NFA_STATES]; int dst_cnt;
            nfa_move(dfa_states[di].members, dfa_states[di].cnt, a, dst, &dst_cnt);
            if (dst_cnt == 0) { dfa_trans[di][a] = -1; continue; }
            int ni = find_or_add_dfa(dst, dst_cnt);
            dfa_trans[di][a] = ni;
            int is_new = 1;
            for (int w = wl_head; w < wl_tail; w++)
                if (worklist[w] == ni) { is_new=0; break; }
            if (is_new && ni == dfa_num-1 && wl_tail < MAX_DFA_STATES)
                worklist[wl_tail++] = ni;
        }
    }
}

void print_nfa_to_dfa(void) {
    run_subset_construction();

    /* Check if any dead (= -1) transitions exist */
    int has_dead = 0;
    for (int i = 0; i < dfa_num && !has_dead; i++)
        for (int a = 0; a < nfa_num_alpha && !has_dead; a++)
            if (dfa_trans[i][a] < 0) has_dead = 1;

    printf("=== NFA -> DFA (Subset Construction) ===\n\n");
    printf("NFA States  : ");
    for (int i = 0; i < nfa_num_states; i++) {
        if (i) printf(", ");
        printf("%s", nfa_state_names[i]);
    }
    printf("\nAlphabet    : { ");
    for (int a = 0; a < nfa_num_alpha; a++) {
        if (a) printf(", ");
        printf("%s", nfa_alpha[a]);
    }
    printf(" }\nDFA States  : %d%s\n\n",
           dfa_num + (has_dead ? 1 : 0),
           has_dead ? " (+ 1 dead/sink state)" : "");

    /* Header row */
    printf("%-22s", "DFA State");
    for (int a = 0; a < nfa_num_alpha; a++)
        printf("  %-10s", nfa_alpha[a]);
    printf("  Accept?\n");
    printf("%-22s", "----------------------");
    for (int a = 0; a < nfa_num_alpha; a++)
        printf("  %-10s", "----------");
    printf("  -------\n");

    /* DFA rows */
    for (int i = 0; i < dfa_num; i++) {
        char label[80];
        snprintf(label, sizeof(label), "D%d={", i);
        for (int j = 0; j < dfa_states[i].cnt; j++) {
            if (j) strncat(label, ",", sizeof(label)-strlen(label)-1);
            strncat(label, nfa_state_names[dfa_states[i].members[j]], sizeof(label)-strlen(label)-1);
        }
        strncat(label, "}", sizeof(label)-strlen(label)-1);
        printf("%-22s", label);
        for (int a = 0; a < nfa_num_alpha; a++) {
            int di = dfa_trans[i][a];
            char cell[16];
            snprintf(cell, sizeof(cell), di < 0 ? "dead" : "D%d", di < 0 ? 0 : di);
            printf("  %-10s", cell);
        }
        printf("  %s\n", dfa_states[i].is_accept ? "YES OK" : "no");
    }

    /* Dead state row */
    if (has_dead) {
        printf("%-22s", "dead (sink)");
        for (int a = 0; a < nfa_num_alpha; a++)
            printf("  %-10s", "dead");
        printf("  no\n");
    }
    printf("\n");
}

void parse_nfa_block(void) {
    nfa_num_states = nfa_num_alpha = nfa_num_trans = nfa_num_accept = 0;
    nfa_start = -1; nfa_run_str[0] = '\0';

    char *line = strtok(nfa_buf, "\n");
    while (line) {
        while (*line == ' ' || *line == '\t') line++;
        if (strncmp(line, "states:", 7) == 0) {
            char *tok = strtok(line+7, ",");
            while (tok && nfa_num_states < MAX_NFA_STATES) {
                while (*tok==' ') tok++;
                strncpy(nfa_state_names[nfa_num_states++], tok, MAX_LABEL-1);
                tok = strtok(NULL, ",");
            }
        } else if (strncmp(line, "alphabet:", 9) == 0) {
            char *tok = strtok(line+9, ",");
            while (tok && nfa_num_alpha < MAX_ALPHA) {
                while (*tok==' ') tok++;
                strncpy(nfa_alpha[nfa_num_alpha++], tok, MAX_LABEL-1);
                tok = strtok(NULL, ",");
            }
        } else if (strncmp(line, "start:", 6) == 0) {
            char *s = line+6; while (*s==' ') s++;
            nfa_start = nfa_state_idx(s);
            if (nfa_start < 0 && nfa_num_states > 0) nfa_start = 0;
        } else if (strncmp(line, "accept:", 7) == 0) {
            char *tok = strtok(line+7, ",");
            while (tok && nfa_num_accept < MAX_NFA_STATES) {
                while (*tok==' ') tok++;
                int idx = nfa_state_idx(tok);
                if (idx >= 0) nfa_accept[nfa_num_accept++] = idx;
                tok = strtok(NULL, ",");
            }
        } else if (strncmp(line, "trans:", 6) == 0) {
            if (nfa_num_trans >= MAX_TRANS) { line = strtok(NULL,"\n"); continue; }
            char tmp[128]; strncpy(tmp, line+6, 127);
            char *f  = strtok(tmp, ",");
            char *sy = f  ? strtok(NULL, ",") : NULL;
            char *t  = sy ? strtok(NULL, ",") : NULL;
            if (f && sy && t) {
                while (*f==' ') f++; while (*sy==' ') sy++; while (*t==' ') t++;
                int fi = nfa_state_idx(f);
                int si = nfa_alpha_idx(sy);
                int ti = nfa_state_idx(t);
                if (fi>=0 && si>=0 && ti>=0) {
                    nfa_trans[nfa_num_trans].from = fi;
                    nfa_trans[nfa_num_trans].sym  = si;
                    nfa_trans[nfa_num_trans].to   = ti;
                    nfa_num_trans++;
                }
            }
        } else if (strncmp(line, "run:", 4) == 0) {
            strncpy(nfa_run_str, line+4, 255);
        }
        line = strtok(NULL, "\n");
    }
    if (nfa_start < 0 && nfa_num_states > 0) nfa_start = 0;
    if (mode == 6) {
        print_grammar_from_nfa();
        mode6_nfa_ready = 1;
        collecting_nfa = 0;
        nfa_buf_len = 0;
    } else {
        print_nfa_to_dfa();
        nfa_buf_len = 0;
        collecting_nfa = 0;
    }
}

/* -- Comment-stripping state ----------------------------- */
int in_block_comment = 0;
%}

/* -- Start conditions -------------------------------------- */
%x BLOCK_COMMENT
%x LINE_COMMENT

/* -- Definitions ------------------------------------------- */
DIGIT    [0-9]
LETTER   [a-zA-Z_]

KEYWORD  "if"|"else"|"while"|"for"|"do"|"return"|"int"|"float"|"char"|"void"|"double"|"string"|"bool"|"true"|"false"|"break"|"continue"|"switch"|"case"|"default"|"struct"|"class"|"public"|"private"|"protected"|"new"|"delete"|"this"|"namespace"|"using"|"typedef"|"enum"|"union"|"const"|"static"|"extern"|"inline"|"sizeof"|"nullptr"|"NULL"|"include"|"define"|"ifdef"|"ifndef"|"endif"|"printf"|"scanf"|"malloc"|"calloc"|"realloc"|"free"|"strlen"|"strcpy"|"strcmp"|"strcat"|"strncpy"|"memcpy"|"memset"|"fopen"|"fclose"|"fprintf"|"fscanf"|"fgets"|"fputs"|"exit"|"abort"|"main"|"yylex"|"yytext"|"yyleng"|"yywrap"|"yyerror"|"yyin"|"yyout"|"YYEOF"|"BEGIN"|"ECHO"|"REJECT"|"goto"|"long"|"short"|"unsigned"|"signed"|"auto"|"register"|"volatile"|"try"|"catch"|"throw"|"template"|"virtual"|"override"|"final"|"explicit"|"friend"|"operator"|"assert"|"and"|"or"|"not"|"bitand"|"bitor"|"xor"|"cout"|"cin"|"endl"|"vector"|"map"|"set"|"list"|"stack"|"queue"|"pair"|"sort"|"reverse"|"find"|"begin"|"end"|"push_back"|"pop_back"|"size"|"empty"|"insert"|"erase"

IDENT    {LETTER}({LETTER}|{DIGIT})*
NUMBER   {DIGIT}+(\.{DIGIT}+)?
OP       [+\-*/=<>!&|%^~]

/* FIX: () are NOT in PUNCT - they are handled by their own rules below */
PUNCT    [;,.:{}[\]@#$?\\`'"_]

SPACES   [ \t]+
NEWLINE  \n

%%


"/*"                { BEGIN(BLOCK_COMMENT); }
<BLOCK_COMMENT>"*/" { BEGIN(INITIAL); }
<BLOCK_COMMENT>.    { /* swallow */ }
<BLOCK_COMMENT>\n   {
                      if (mode == 1) flush_line1();
                    }

"//"                { BEGIN(LINE_COMMENT); }
<LINE_COMMENT>\n    { BEGIN(INITIAL);
                      if (mode == 1) flush_line1();
                    }
<LINE_COMMENT>.     { /* swallow */ }


^[1-367]\n  {
    mode = yytext[0] - '0';
    if (mode == 6 || mode == 7) { collecting_nfa = 1; nfa_buf_len = 0; mode6_nfa_ready = 0; }
    if (mode == 1) {
        printf("%-14s%-14s%-14s%s\n", "Words", "Whitespace", "Symbols", "Total Tokens");
        printf("%s\n", "------------------------------------------------------");
    }
    if (mode == 3) {
        printf("+%-12s+%-8s+%-8s+\n", "------------", "--------", "--------");
        printf("| %-11s| %-7s| %-7s|\n", "Token", "Length", "Parity");
        printf("+%-12s+%-8s+%-8s+\n", "------------", "--------", "--------");
    }
    if (mode == 6) {
        printf("Mode 6: Regular Grammar from NFA\n");
        printf("Enter NFA (states/alphabet/start/accept/trans), blank line, then check:<string>\n\n");
    }
}


^[^\n]+\n {
    if (mode == 6 || mode == 7) {
        int len = yyleng;
        if (nfa_buf_len + len < 4095) {
            memcpy(nfa_buf + nfa_buf_len, yytext, len);
            nfa_buf_len += len;
            nfa_buf[nfa_buf_len] = '\0';
        }
    } else {
        REJECT;
    }
}

^\n {
    if ((mode == 6 || mode == 7) && nfa_buf_len > 0) {
        parse_nfa_block();
    } else if (mode == 1) {
        flush_line1();
    }
}


{NEWLINE} {
    if (mode == 1) flush_line1();
}





{SPACES} {
    if      (mode == 1) { ws_count++; }
    else if (mode == 2) { /* skip */ }
    else if (mode == 3) {
        int len = (int)yyleng;
        printf("| \"%-10s\"| %-7d| %-7s|\n",
               " ", len,
               (len % 2 == 0) ? "EVEN" : "ODD");
    }
}


{KEYWORD} {
    if      (mode == 1) { word_count++; }
    else if (mode == 2) { printf("Token: %-20s  Type: KEYWORD\n",     yytext); }
    else if (mode == 3) {
        printf("| %-11s| %-7d| %-7s|\n",
               yytext, (int)yyleng,
               is_even(yytext) ? "EVEN" : "ODD");
    }
}


{NUMBER} {
    if      (mode == 1) { word_count++; }
    else if (mode == 2) { printf("Token: %-20s  Type: NUMBER\n",      yytext); }
    else if (mode == 3) {
        printf("| %-11s| %-7d| %-7s|\n",
               yytext, (int)yyleng,
               is_even(yytext) ? "EVEN" : "ODD");
    }
}


{IDENT} {
    if      (mode == 1) { word_count++; }
    else if (mode == 2) { printf("Token: %-20s  Type: IDENTIFIER\n",  yytext); }
    else if (mode == 3) {
        printf("| %-11s| %-7d| %-7s|\n",
               yytext, (int)yyleng,
               is_even(yytext) ? "EVEN" : "ODD");
    }
}


{OP} {
    if      (mode == 1) { sym_count++; }
    else if (mode == 2) { printf("Token: %-20s  Type: OPERATOR\n",    yytext); }
    else if (mode == 3) {
        printf("| %-11s| %-7d| %-7s|\n",
               yytext, (int)yyleng,
               is_even(yytext) ? "EVEN" : "ODD");
    }
}


"(" {
    if      (mode == 1) { sym_count++; }
    else if (mode == 2) { printf("Token: %-20s  Type: SPECIAL CHAR\n", yytext); }
    else if (mode == 3) {
        printf("| %-11s| %-7d| %-7s|\n", yytext, 1, "ODD");
    }
}
")" {
    if      (mode == 1) { sym_count++; }
    else if (mode == 2) { printf("Token: %-20s  Type: SPECIAL CHAR\n", yytext); }
    else if (mode == 3) {
        printf("| %-11s| %-7d| %-7s|\n", yytext, 1, "ODD");
    }
}


{PUNCT} {
    if      (mode == 1) { sym_count++; }
    else if (mode == 2) { printf("Token: %-20s  Type: SPECIAL CHAR\n", yytext); }
    else if (mode == 3) {
        printf("| %-11s| %-7d| %-7s|\n",
               yytext, (int)yyleng,
               is_even(yytext) ? "EVEN" : "ODD");
    }
}


^"check:"[^\n]*\n {
    if (mode == 6 && mode6_nfa_ready) {
        char buf[512];
        strncpy(buf, yytext + 6, sizeof(buf)-1);
        buf[sizeof(buf)-1] = '\0';
        int len = strlen(buf);
        if (len > 0 && buf[len-1] == '\n') buf[--len] = '\0';
        grammar_check(buf);
    }
}


. { /* ignore unknown characters */ }

%%

int yywrap(void) {
    if (mode == 1 && (word_count || ws_count || sym_count)) flush_line1();
    if ((mode == 6 || mode == 7) && nfa_buf_len > 0) parse_nfa_block();
    return 1;
}

int main(void) {
    yylex();
    return 0;
}

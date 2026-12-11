#ifndef OS7HAL_H
#define OS7HAL_H

#import <Foundation/Foundation.h>

/* ============================================================================
 * OS7HAL — Donanım Soyutlama Katmanı
 * Ses, Parlaklık, Güç/Uyku ve Yazdırma işlemlerini çekirdekten soyutlar.
 * ============================================================================ */

static inline int os7HALGetVolume(void)
{
    int curVol = 75;
    FILE *fp = popen("amixer get Master 2>/dev/null | grep -o '[0-9]*%' | head -n1 | tr -d '%'", "r");
    if (fp) {
        int v = 0;
        if (fscanf(fp, "%d", &v) == 1 && v >= 0 && v <= 100) curVol = v;
        pclose(fp);
    }
    return curVol;
}

static inline void os7HALSetVolume(int pct)
{
    if (pct < 0) pct = 0;
    if (pct > 100) pct = 100;
    NSString *cmd = [NSString stringWithFormat:
        @"amixer -q sset Master %d%% unmute >/dev/null 2>&1 || amixer -q sset PCM %d%% unmute >/dev/null 2>&1",
        pct, pct];
    system([cmd UTF8String]);
}

static inline void os7HALSleepDisplay(void)
{
    system("sleep 0.2 && xset dpms force off >/dev/null 2>&1 &");
}

static inline void os7HALPrintFile(NSString *filePath)
{
    if (!filePath || [filePath length] == 0) return;
    NSString *esc = [filePath stringByReplacingOccurrencesOfString: @"'" withString: @"'\"'\"'"];
    NSString *cmd = [NSString stringWithFormat: @"lp '%@' >/dev/null 2>&1 &", esc];
    system([cmd UTF8String]);
}

#endif /* OS7HAL_H */

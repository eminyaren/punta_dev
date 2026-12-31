#ifndef Punta_SOUND_H
#define Punta_SOUND_H

#import <Foundation/Foundation.h>
#import "PuntaSecurity.h"
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

/* ============================================================================
 * PuntaKit Centralized Alert & UI Sound Synthesizer (Pure static inline, .prefPane-safe)
 * Generates clean 16-bit PCM WAV tones into puntaRuntimeDir() and plays via
 * PipeWire/PulseAudio (paplay) or ALSA (aplay) asynchronously.
 * ============================================================================ */

static inline void puntaWriteWav16(const char *path, const int16_t *samples, uint32_t numSamples, uint32_t sampleRate)
{
    FILE *fp = fopen(path, "wb");
    if (!fp) return;
    uint32_t dataSize = numSamples * 2;
    uint32_t chunkSize = 36 + dataSize;
    uint16_t audioFmt = 1, numCh = 1, bitsPerSample = 16;
    uint32_t byteRate = sampleRate * 2;
    uint16_t blockAlign = 2;
    uint32_t subchunk1Size = 16;

    fwrite("RIFF", 1, 4, fp);
    fwrite(&chunkSize, 4, 1, fp);
    fwrite("WAVE", 1, 4, fp);
    fwrite("fmt ", 1, 4, fp);
    fwrite(&subchunk1Size, 4, 1, fp);
    fwrite(&audioFmt, 2, 1, fp);
    fwrite(&numCh, 2, 1, fp);
    fwrite(&sampleRate, 4, 1, fp);
    fwrite(&byteRate, 4, 1, fp);
    fwrite(&blockAlign, 2, 1, fp);
    fwrite(&bitsPerSample, 2, 1, fp);
    fwrite("data", 1, 4, fp);
    fwrite(&dataSize, 4, 1, fp);
    fwrite(samples, 2, numSamples, fp);
    fclose(fp);
}

static inline void puntaPlayAlertSound(NSString *soundName)
{
    if (!soundName || [soundName length] == 0) {
        soundName = [[NSUserDefaults standardUserDefaults] stringForKey: @"PuntaAlertSound"];
    }
    if (!soundName || [soundName length] == 0) soundName = @"Classic Beep";

    int kind = 0; /* 0 = Classic Beep, 1 = Platinum Chime, 2 = Soft Click */
    NSString *tag = @"classic";
    if ([soundName isEqualToString: @"Platinum Chime"]) {
        kind = 1; tag = @"chime";
    } else if ([soundName isEqualToString: @"Soft Click"]) {
        kind = 2; tag = @"click";
    }

    NSString *rtDir = puntaRuntimeDir();
    if (!rtDir) return;
    NSString *wavPath = [rtDir stringByAppendingPathComponent:
        [NSString stringWithFormat: @"alert_%@.wav", tag]];
    if (![[NSFileManager defaultManager] fileExistsAtPath: wavPath]) {
        const uint32_t sr = 22050;
        uint32_t n = (kind == 1) ? (sr * 260 / 1000) : (kind == 2 ? (sr * 45 / 1000) : (sr * 140 / 1000));
        int16_t *buf = (int16_t *)malloc(n * sizeof(int16_t));
        if (buf) {
            uint32_t i;
            for (i = 0; i < n; i++) {
                double t = (double)i / (double)sr;
                double env = 1.0;
                double fadeIn = (t < 0.006) ? (t / 0.006) : 1.0;
                double val = 0.0;
                if (kind == 0) {
                    /* Classic Beep: 880 Hz clean tone */
                    double dur = (double)n / (double)sr;
                    double fadeOut = (dur - t < 0.025) ? ((dur - t) / 0.025) : 1.0;
                    env = fadeIn * fadeOut;
                    val = sin(2.0 * 3.14159265 * 880.0 * t);
                } else if (kind == 1) {
                    /* Platinum Chime: C6 + E6 harmonic chime with exponential decay */
                    env = fadeIn * exp(-t * 9.5);
                    val = 0.60 * sin(2.0 * 3.14159265 * 1046.5 * t)
                        + 0.40 * sin(2.0 * 3.14159265 * 1318.5 * t);
                } else {
                    /* Soft Click: crisp 45 ms percussive click */
                    env = fadeIn * exp(-t * 65.0);
                    double freq = 1400.0 - 800.0 * (t / 0.045);
                    val = sin(2.0 * 3.14159265 * freq * t);
                }
                double s = val * env * 14000.0;
                if (s > 32767.0) s = 32767.0;
                if (s < -32767.0) s = -32767.0;
                buf[i] = (int16_t)s;
            }
            puntaWriteWav16([wavPath UTF8String], buf, n, sr);
            free(buf);
        }
    }

    NSString *q = puntaShellQuote(wavPath);
    NSString *cmd = [NSString stringWithFormat:
        @"(paplay %@ >/dev/null 2>&1 || aplay -q %@ >/dev/null 2>&1) &", q, q];
    system([cmd UTF8String]);
}

#endif /* Punta_SOUND_H */

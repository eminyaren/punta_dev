#ifndef PUNTA_TEXT_FIT_H
#define PUNTA_TEXT_FIT_H

#import <AppKit/AppKit.h>

/* Truncate long dynamic names (usernames, filenames) for single-line UI labels.
 * Always pass the full untruncated text as the tooltip via puntaSetStatusText(). */
static inline NSString *puntaShortDisplayName(NSString *name, NSUInteger maxChars)
{
    if (!name) return @"";
    if (maxChars < 4) maxChars = 4;
    if ([name length] <= maxChars) return name;
    return [[name substringToIndex: maxChars - 3] stringByAppendingString: @"..."];
}

/* Configure a single-line status NSTextField to truncate cleanly at the tail. */
static inline void puntaConfigureStatusLabel(NSTextField *label)
{
    if (!label) return;
    id cell = [label cell];
    if ([cell respondsToSelector: @selector(setLineBreakMode:)]) {
        [cell setLineBreakMode: NSLineBreakByTruncatingTail];
    }
}

/* Set a status label's visible text and attach the full untruncated text as its hover tooltip. */
static inline void puntaSetStatusText(NSTextField *label, NSString *displayText, NSString *fullTooltip)
{
    if (!label) return;
    NSString *shown = displayText ? displayText : @"";
    NSString *tip = (fullTooltip && [fullTooltip length] > 0) ? fullTooltip : shown;
    [label setStringValue: shown];
    [label setToolTip: tip];
}

#endif /* PUNTA_TEXT_FIT_H */

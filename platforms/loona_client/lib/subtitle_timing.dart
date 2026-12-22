const subtitleDelayLimit = 10000;

int clampSubtitleDelay(int milliseconds) =>
    milliseconds.clamp(-subtitleDelayLimit, subtitleDelayLimit);

// What RIFE Kit keeps of the choice of a person and of the test of this device (app/lib/src/state: playback.dart, speed_test.dart), read by the part of the extension that lies in other pages
import type { Kept as ForEngine } from 'rife.cpp/choice';

export interface Kept extends ForEngine {
  language?: string; // of the texts; none: that of the browser
  sites?: Record<string, string[]>; // web/extension/settings.js
  monitor?: boolean; // the numbers of the player are written on the video (monitor.ts)
}
// What plays over a video (cover.ts)
export interface Choice {
  chosen: string;
  of: Record<string, string>; // the level of each preset, if known
}

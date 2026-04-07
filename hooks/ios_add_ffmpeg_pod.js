#!/usr/bin/env node

/**
 * Cordova hook: ensures ffmpeg-kit pod is added to platforms/ios/Podfile
 * using :podspec => URL (because ffmpeg-kit is retired and default pods may fail).
 */
const fs = require('fs');
const path = require('path');

module.exports = function (ctx) {
  try {
    const projectRoot = ctx.opts.projectRoot || process.cwd();
    const podfilePath = path.join(projectRoot, 'platforms', 'ios', 'Podfile');

    if (!fs.existsSync(podfilePath)) return;

    let content = fs.readFileSync(podfilePath, 'utf8');

    const podLine = `  pod 'ffmpeg-kit-ios-full', :podspec => 'https://raw.githubusercontent.com/luthviar/ffmpeg-kit-ios-full/main/ffmpeg-kit-ios-full.podspec'`;

    if (content.includes("ffmpeg-kit-ios-full")) {
      // already present (maybe normal pod or podspec)
      return;
    }

    // Insert after first "target '...'" line, inside target block.
    const targetRe = /(target\s+['"][^'"]+['"]\s+do\s*\n)/m;
    if (targetRe.test(content)) {
      content = content.replace(targetRe, `$1${podLine}\n`);
    } else {
      // Fallback: append at end (not ideal but better than nothing)
      content += `\n${podLine}\n`;
    }

    fs.writeFileSync(podfilePath, content, 'utf8');
    console.log('[rtsp-player] Added ffmpeg-kit-ios-full podspec line to Podfile');
  } catch (e) {
    console.warn('[rtsp-player] Failed to patch Podfile for ffmpeg-kit:', e && e.message ? e.message : e);
  }
};

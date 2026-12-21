const fs = require('fs');
const path = require('path');
const { pathToFileURL } = require('url');
const { chromium } = require('playwright');

async function main() {
  const [htmlPath, outputDirectory, edgePath] = process.argv.slice(2);
  if (!htmlPath || !outputDirectory) {
    throw new Error('Usage: node render-html.cjs <htmlPath> <outputDirectory> [edgePath]');
  }

  const resolvedHtml = path.resolve(htmlPath);
  const resolvedOutput = path.resolve(outputDirectory);
  fs.mkdirSync(resolvedOutput, { recursive: true });

  const launchOptions = {
    headless: true,
    args: [
      '--disable-extensions',
      '--disable-background-networking',
      '--no-first-run',
      '--no-default-browser-check',
    ],
  };
  if (edgePath && fs.existsSync(edgePath)) {
    launchOptions.executablePath = edgePath;
  }

  const browser = await chromium.launch(launchOptions);
  try {
    const page = await browser.newPage({ viewport: { width: 1440, height: 1000 }, deviceScaleFactor: 1 });
    const baseName = path.basename(resolvedHtml, path.extname(resolvedHtml));
    async function capture(width, height) {
      await page.setViewportSize({ width, height });
      await page.goto(pathToFileURL(resolvedHtml).href, { waitUntil: 'load' });
      await page.evaluate(() => document.fonts.ready);
      const size = await page.evaluate(() => ({
        width: document.documentElement.scrollWidth,
        height: document.documentElement.scrollHeight,
      }));
      if (size.width > width) {
        throw new Error(`Page overflows at ${width}px (content width ${size.width}px)`);
      }
      const screenshot = path.join(resolvedOutput, `${baseName}-${width}.png`);
      await page.screenshot({ path: screenshot });
      // Bound the bitmap size for exceptionally long reports.
      let fullPage = null;
      if (size.height > height && size.height <= 16000) {
        fullPage = path.join(resolvedOutput, `${baseName}-${width}-full.png`);
        await page.screenshot({ path: fullPage, fullPage: true });
      }
      return { screenshot, fullPage };
    }
    const desktop = await capture(1440, 1000);
    const mobile = await capture(390, 844);
    process.stdout.write(JSON.stringify({
      desktopPath: desktop.screenshot, mobilePath: mobile.screenshot,
      desktopFull: desktop.fullPage, mobileFull: mobile.fullPage,
    }));
  } finally {
    await browser.close();
  }
}

main().catch((error) => {
  process.stderr.write(String(error && error.stack ? error.stack : error));
  process.exit(1);
});

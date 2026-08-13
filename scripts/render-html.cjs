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
    await page.goto(pathToFileURL(resolvedHtml).href, { waitUntil: 'load' });
    await page.evaluate(() => document.fonts && document.fonts.ready);
    const baseName = path.basename(resolvedHtml, path.extname(resolvedHtml));
    const desktopPath = path.join(resolvedOutput, `${baseName}-1440.png`);
    const mobilePath = path.join(resolvedOutput, `${baseName}-390.png`);
    await page.screenshot({ path: desktopPath, fullPage: false });
    await page.setViewportSize({ width: 390, height: 844 });
    await page.reload({ waitUntil: 'load' });
    await page.evaluate(() => document.fonts && document.fonts.ready);
    await page.screenshot({ path: mobilePath, fullPage: false });
    process.stdout.write(JSON.stringify({ desktopPath, mobilePath }));
  } finally {
    await browser.close();
  }
}

main().catch((error) => {
  process.stderr.write(String(error && error.stack ? error.stack : error));
  process.exit(1);
});

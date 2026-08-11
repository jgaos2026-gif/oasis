const fs = require('node:fs');
const path = require('node:path');
const packager = require('electron-packager');

async function main() {
  const root = path.resolve(__dirname, '..');
  const outputDir = path.join(root, 'dist');

  fs.rmSync(outputDir, { recursive: true, force: true });

  const builds = await packager({
    dir: root,
    name: 'OASIS Control Room',
    platform: 'win32',
    arch: 'x64',
    out: outputDir,
    overwrite: true,
    asar: true,
    prune: true,
    executableName: 'OASIS Control Room',
    ignore: [
      /^\/dist(\/|$)/,
      /^\/scripts(\/|$)/,
      /^\/\.git(\/|$)/
    ],
    extraResource: [
      path.join(root, '..', 'control-room'),
      path.join(root, '..', 'runtime'),
      path.join(root, '..', 'config'),
      path.join(root, '..', 'contracts')
    ]
  });

  console.log(builds.join('\n'));
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
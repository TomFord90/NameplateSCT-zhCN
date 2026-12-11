import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';

const repoDir = path.resolve(import.meta.dirname, '../..');
const safeArg = `safe.directory=${repoDir.replaceAll('\\', '/')}`;

// Parse --download-to <path>
let downloadTo = '';
const args = process.argv.slice(2);
for (let i = 0; i < args.length; i++) {
  if (args[i] === '--download-to' && args[i + 1]) {
    downloadTo = args[i + 1];
    i++;
  }
}

// 1. Read local upstream baseline version
const tocText = execFileSync('git', ['-C', repoDir, '-c', safeArg, 'show', 'upstream:NameplateSCT.toc'], {
  encoding: 'utf8',
});
const verMatch = tocText.match(/^##\s*Version:\s*([^\r\n]+)/m);
const localVersion = verMatch ? verMatch[1].trim() : '';

// 2. Query CurseForge metadata via CFWidget (with retry + PowerShell TLS 1.2 fallback)
async function fetchCfWidget() {
  let lastErr;
  for (let attempt = 1; attempt <= 3; attempt++) {
    try {
      const res = await fetch('https://api.cfwidget.com/1792629', {
        headers: { 'User-Agent': 'NameplateSCT-zhCN-Updater/1.0' },
        signal: AbortSignal.timeout(15000),
      });
      if (!res.ok) throw new Error(`CFWidget HTTP ${res.status} ${res.statusText}`);
      return await res.json();
    } catch (err) {
      lastErr = err;
      if (attempt < 3) await new Promise((r) => setTimeout(r, 1500));
    }
  }
  try {
    const psCmd = `
      [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
      $ProgressPreference = 'SilentlyContinue'
      (Invoke-WebRequest -Uri 'https://api.cfwidget.com/1792629' -UseBasicParsing -TimeoutSec 20).Content
    `;
    const raw = execFileSync('powershell', ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command', psCmd], {
      encoding: 'utf8',
    });
    return JSON.parse(raw);
  } catch (psErr) {
    throw new Error(`CFWidget fetch failed (${lastErr?.message}; fallback: ${psErr?.message})`);
  }
}

const data = await fetchCfWidget();
const files = Array.isArray(data.files) ? data.files : [];
const releases = files.filter((f) => f.type === 'release');
const pool = releases.length > 0 ? releases : files;
if (pool.length === 0) {
  throw new Error('No files returned from CFWidget for project 1792629.');
}

pool.sort((a, b) => new Date(b.uploaded_at || 0) - new Date(a.uploaded_at || 0));
const latest = pool[0];

let remoteVersion = '';
const dispM = String(latest.display || '').match(/v?(\d+(?:\.\d+)+)/i);
const nameM = String(latest.name || '').match(/v?(\d+(?:\.\d+)+)/i);
if (dispM) remoteVersion = dispM[1];
else if (nameM) remoteVersion = nameM[1];

// 3. Build CurseForge CDN URL using thousands-based splitting (supports 7- and 8-digit file IDs)
const fileId = Number(latest.id);
const seg1 = Math.floor(fileId / 1000);
const seg2 = fileId % 1000;
const encodedName = encodeURIComponent(String(latest.name || 'NameplateSCT.zip'));
const downloadUrl = `https://edge.forgecdn.net/files/${seg1}/${seg2}/${encodedName}`;

function compareVersions(a, b) {
  const pa = String(a).split('.').map((x) => Number.parseInt(x, 10));
  const pb = String(b).split('.').map((x) => Number.parseInt(x, 10));
  if (pa.some(Number.isNaN) || pb.some(Number.isNaN)) {
    return a === b ? 0 : 1;
  }
  const len = Math.max(pa.length, pb.length);
  for (let i = 0; i < len; i++) {
    const va = pa[i] || 0;
    const vb = pb[i] || 0;
    if (va !== vb) return va > vb ? 1 : -1;
  }
  return 0;
}

const hasUpdate = Boolean(remoteVersion && localVersion && compareVersions(remoteVersion, localVersion) > 0);

let downloadedBytes = 0;
if (downloadTo) {
  const parent = path.dirname(downloadTo);
  if (parent) fs.mkdirSync(parent, { recursive: true });
  let dlErr;
  for (let attempt = 1; attempt <= 3; attempt++) {
    try {
      const psScript = `
        $ErrorActionPreference = 'Stop'
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $ProgressPreference = 'SilentlyContinue'
        Invoke-WebRequest -Uri '${downloadUrl.replaceAll("'", "''")}' -OutFile '${downloadTo.replaceAll("'", "''")}' -UseBasicParsing -TimeoutSec 60
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $z = [System.IO.Compression.ZipFile]::OpenRead('${downloadTo.replaceAll("'", "''")}')
        try {
          if ($z.Entries.Count -eq 0) { throw 'Downloaded archive is empty.' }
        } finally {
          $z.Dispose()
        }
      `;
      execFileSync('powershell', ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command', psScript], {
        stdio: 'inherit',
      });
      dlErr = null;
      break;
    } catch (err) {
      dlErr = err;
      if (attempt < 3) await new Promise((r) => setTimeout(r, 1500));
    }
  }
  if (dlErr) throw dlErr;
  downloadedBytes = fs.statSync(downloadTo).size;
}

console.log(
  JSON.stringify(
    {
      localVersion,
      remoteVersion,
      hasUpdate,
      fileId,
      fileName: String(latest.name || ''),
      display: String(latest.display || ''),
      uploadedAt: String(latest.uploaded_at || ''),
      pageUrl: String(latest.url || ''),
      downloadUrl,
      downloadedBytes,
    },
    null,
    2
  )
);

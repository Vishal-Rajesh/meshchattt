// Fetch the two pinned lint artifacts with bounded parallel HTTP ranges, then
// verify Google's published SHA-1 before populating Gradle's local file store.
// Build-time helper only; MeshChat runtime has no dependency on Node or a server.
const fs = require('node:fs/promises');
const path = require('node:path');
const os = require('node:os');
const crypto = require('node:crypto');
const version = '31.11.1';
const group = 'com.android.tools.external.com-intellij';
const root = path.resolve(__dirname, '../build/downloads/lint');
const artifacts = [
  { name: 'intellij-core', size: 37724225 },
  { name: 'kotlin-compiler', size: 50332514 },
];
const pause = ms => new Promise(resolve => setTimeout(resolve, ms));
async function request(url, options = {}) {
  for (let attempt = 0; attempt < 5; attempt++) {
    try {
      const response = await fetch(url, { ...options, signal: AbortSignal.timeout(60000) });
      if (!response.ok) { await response.body?.cancel(); throw Error(`HTTP ${response.status}`); }
      return response;
    } catch (error) {
      if (attempt === 4) throw error;
      await pause(500 * 2 ** attempt);
    }
  }
}
async function main() {
  await fs.mkdir(root, { recursive: true });
  const jobs = [];
  const chunkSize = 512 * 1024;
  for (const artifact of artifacts) {
    artifact.url = `https://dl.google.com/dl/android/maven2/com/android/tools/external/com-intellij/${artifact.name}/${version}/${artifact.name}-${version}.jar`;
    artifact.expected = (await (await request(`${artifact.url}.sha1`)).text()).trim().toLowerCase();
    if (!/^[a-f0-9]{40}$/.test(artifact.expected)) throw Error('Invalid published checksum');
    artifact.parts = [];
    for (let start = 0; start < artifact.size; start += chunkSize) {
      const end = Math.min(start + chunkSize, artifact.size) - 1;
      const file = path.join(root, `${artifact.name}.part-${start}`);
      artifact.parts.push(file);
      jobs.push({ artifact, start, end, file });
    }
  }
  let cursor = 0, completed = 0;
  const workers = await Promise.allSettled(Array.from({ length: 8 }, async () => {
    while (cursor < jobs.length) {
      const job = jobs[cursor++];
      const length = job.end - job.start + 1;
      const cached = await fs.stat(job.file).catch(() => null);
      if (cached?.size !== length) {
        let done = false;
        for (let attempt = 0; attempt < 5 && !done; attempt++) {
          try {
            const response = await request(job.artifact.url, { headers: { Range: `bytes=${job.start}-${job.end}` } });
            if (response.status !== 206 || response.headers.get('content-range') !== `bytes ${job.start}-${job.end}/${job.artifact.size}`) {
              await response.body?.cancel(); throw Error('Unexpected range response');
            }
            const bytes = Buffer.from(await response.arrayBuffer());
            if (bytes.length !== length) throw Error('Truncated range');
            await fs.writeFile(job.file, bytes);
            done = true;
          } catch (error) {
            if (attempt === 4) throw error;
            await pause(500 * 2 ** attempt);
          }
        }
      }
      completed++;
      if (completed % 16 === 0 || completed === jobs.length) console.log(`Downloaded ${completed}/${jobs.length} verified-length ranges`);
    }
  }));
  const failed = workers.filter(worker => worker.status === 'rejected');
  if (failed.length) throw Error(`${failed.length} download workers failed. Run again to resume completed ranges. ${failed[0].reason.message}`);
  const integrity = [];
  for (const artifact of artifacts) {
    const file = path.join(root, `${artifact.name}-${version}.jar`);
    const output = await fs.open(file, 'w');
    const hash = crypto.createHash('sha1');
    let size = 0;
    try {
      for (const part of artifact.parts) {
        const bytes = await fs.readFile(part);
        hash.update(bytes); size += bytes.length;
        await output.writeFile(bytes);
      }
    } finally { await output.close(); }
    const actual = hash.digest('hex');
    if (size !== artifact.size || actual !== artifact.expected) throw Error(`${artifact.name}: integrity check failed; Gradle cache was not populated`);
    const cache = path.join(os.homedir(), '.gradle/caches/modules-2/files-2.1', group, artifact.name, version, actual);
    await fs.mkdir(cache, { recursive: true });
    await fs.copyFile(file, path.join(cache, path.basename(file)));
    integrity.push({ name: artifact.name, version, url: artifact.url, bytes: size, sha1: actual });
    console.log(`${artifact.name}: published SHA-1 verified (${actual}); Gradle file cache populated`);
  }
  await fs.writeFile(path.join(root, 'integrity.json'), JSON.stringify(integrity, null, 2));
}
main().catch(error => { console.error(error.message); process.exitCode = 1; });

// Build once for both native launchers. The offline page has no runtime dependencies.
import { build } from "esbuild";
import { gzipSync } from "node:zlib";
import { fileURLToPath } from "node:url";
import { mkdir, readFile, readdir, writeFile } from "node:fs/promises";
import path from "node:path";

const here = fileURLToPath(new URL(".", import.meta.url));
const read = async name => (await readFile(path.join(here, name), "utf8")).replace(/\r\n/g, "\n");
const engine = await build({
  absWorkingDir: here, entryPoints: ["worker.js"], platform: "browser",
  target: "es2022", format: "iife", bundle: true, minify: true,
  legalComments: "inline", write: false, metafile: true,
});

// Retain the license of every package included in the browser bundle.
const packages = new Set(Object.keys(engine.metafile.inputs)
  .map(input => input.match(/^.*node_modules\/(?:@[^/]+\/)?[^/]+/)?.[0]).filter(Boolean));
const licenses = [];
for (const dir of [...packages].sort()) {
  const info = JSON.parse(await read(dir + "/package.json"));
  const files = await readdir(path.join(here, dir));
  const notices = files.filter(name => /^(license|copying|notice)(?:-MIT|\.txt|\.md)?$/i.test(name));
  // quicktype-core does not ship a license file in its npm distribution.
  if (info.name === "quicktype-core" && info.license === "Apache-2.0" && !notices.length) {
    notices.push("../../Quicktype.LICENSE");
  }
  if (!notices.length) throw Error("Missing license for " + info.name);
  licenses.push(info.name + " " + info.version + " · " + info.license);
  for (const name of notices) licenses.push(await read(path.join(dir, name)));
}
const payload = gzipSync(engine.outputFiles[0].contents, {level: 9}).toString("base64");
const parts = {
  STYLE: await read("style.css"),
  SCRIPT: await read("app.js"),
  ENGINE: payload,
  NOTICES: licenses.join("\n").replaceAll("&", "&amp;").replaceAll("<", "&lt;")
};
const html = (await read("page.html")).replace(/@@([A-Z]+)@@/g, (_, name) => parts[name]);
if (!html.startsWith("<!doctype html><!-- JobsQuicktype:v1 -->\n") || Buffer.byteLength(html) >= 1000000) {
  throw Error("Check deployment marker and GitHub Contents API payload size");
}
for (const [system, suffix] of [["MacOS", "command"], ["WindowsOS", "ps1"]]) {
  const name = `【${system}】Quicktype`;
  const folder = path.resolve(here, "../..", `Others@${system}`, `${name}.${suffix}`, `${name}部署.${suffix}`, ".官网");
  await mkdir(folder, { recursive: true });
  await writeFile(path.join(folder, "index.html"), html);
  console.log(system, Buffer.byteLength(html), "bytes");
}

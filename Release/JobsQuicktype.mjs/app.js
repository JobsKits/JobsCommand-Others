"use strict";

const messages = {
  zh: "仅在本机转换|目标语言|模型名称|仅生成类型|打开文件|格式化|清空|载入示例|复制|下载|开源许可|关闭|粘贴 JSON 或拖入文件|等待输入|正在生成|已生成|转换失败|已复制|请手动复制|行|请使用字母、数字和下划线，以字母或下划线开头|需要支持 Web Worker 和 gzip 解压的现代浏览器|文件过大|输出文件",
  tw: "僅在本機轉換|目標語言|模型名稱|僅產生型別|開啟檔案|格式化|清空|載入範例|複製|下載|開放原始碼授權|關閉|貼上 JSON 或拖入檔案|等待輸入|正在產生|已產生|轉換失敗|已複製|請手動複製|行|名稱須由英文字母、數字和底線組成，首字不能為數字|瀏覽器須支援 Web Worker 與 gzip 解壓縮|檔案過大|輸出檔案",
  en: "Processed locally|Language|Type name|Types only|Open file|Format|Clear|Load example|Copy|Download|Licenses|Close|Paste JSON or drop a file|Waiting for JSON|Generating|Generated|Conversion failed|Copied|Copy the selection manually|lines|Use letters, digits or underscores. Start with a letter or underscore.|Use a browser with Web Workers and gzip decompression.|File too large|Output file",
  ja: "端末内で処理|言語|型名|型のみ|開く|整形|クリア|サンプル|コピー|保存|ライセンス|閉じる|JSON を貼り付けるかファイルをドロップ|入力待ち|生成中|生成済み|変換失敗|コピー済み|手動でコピーしてください|行|半角英数字と _ を使用し、数字で始めないでください|Web Worker と gzip 解凍が必要です|ファイルが大きすぎます|出力ファイル",
  ko: "기기에서만 처리|언어|타입 이름|타입만|열기|정렬|지우기|예제 열기|복사|다운로드|라이선스|닫기|JSON을 붙여넣거나 파일을 놓으세요|입력 대기 중|생성 중|생성 완료|변환 실패|복사 완료|직접 복사하세요|줄|영문자와 숫자 및 _ 만 사용하고 숫자로 시작하지 마세요|Web Worker 및 gzip 압축 해제 기능이 필요합니다|파일이 너무 큽니다|출력 파일",
  fr: "Traitement local|Langage|Nom du type|Types seuls|Ouvrir|Formater|Effacer|Exemple|Copier|Télécharger|Licences|Fermer|Collez du JSON ou déposez un fichier|En attente|Génération…|Généré|Échec|Copié|Copiez la sélection|lignes|Utilisez A-Z, a-z, 0-9 et _ sans chiffre initial.|Web Worker et décompression gzip requis.|Fichier trop volumineux|Fichier de sortie",
  es: "Procesado local|Lenguaje|Nombre del tipo|Solo tipos|Abrir|Formatear|Borrar|Ejemplo|Copiar|Descargar|Licencias|Cerrar|Pega JSON o suelta un archivo|Sin datos|Generando|Generado|Error|Copiado|Copia la selección|líneas|Usa A-Z, a-z, 0-9 y _ sin dígito inicial.|Se requiere Web Worker y descompresión gzip.|Archivo demasiado grande|Archivo de salida",
  de: "Lokal verarbeitet|Sprache|Typname|Nur Typen|Öffnen|Formatieren|Leeren|Beispiel|Kopieren|Speichern|Lizenzen|Schließen|JSON einfügen oder Datei ablegen|Warte auf JSON|Erzeuge Code|Erstellt|Fehler|Kopiert|Auswahl manuell kopieren|Zeilen|A-Z, a-z, 0-9 und _ verwenden, keine Ziffer am Anfang.|Web Worker und gzip-Dekompression erforderlich.|Datei zu groß|Ausgabedatei",
  ru: "Локальная обработка|Язык|Имя типа|Только типы|Открыть|Формат|Очистить|Пример|Копировать|Скачать|Лицензии|Закрыть|Вставьте JSON или перетащите файл|Ожидание|Генерация|Готово|Ошибка|Скопировано|Скопируйте вручную|строк|Используйте A-Z, a-z, 0-9 и _, не начинайте с цифры.|Нужны Web Worker и распаковка gzip.|Файл слишком большой|Выходной файл",
  bo: "འཕྲུལ་ཆས་ནང་སྒྱུར།|སྐད་ཡིག|མིང་།|རིགས་ཁོ་ན།|ཁ་ཕྱེ།|རྣམ་གཞག|བསུབ།|དཔེ་མཚོན།|ངོ་བཤུས།|ཕབ་ལེན།|ཆོག་མཆན།|སྒོ་རྒྱག|JSON སྦྱར་བའམ་ཡིག་ཆ་འདྲུད།|སྒུག་བཞིན་ཡོད།|སྐྲུན་བཞིན་ཡོད།|གྲུབ་ཟིན།|མ་གྲུབ།|ངོ་བཤུས་ཟིན།|ལག་བཟོས་ངོ་བཤུས།|ཕྲེང་།|A-Z a-z 0-9 _ སྤྱོད། ཨང་ཀིས་འགོ་མ་འཛུགས།|Web Worker དང་ gzip དགོས།|ཡིག་ཆ་ཆེ་དྲགས།|ཡིག་ཆ།"
};
const $ = id => document.getElementById(id);
const keys = "private target name only import format clear sample copy save license close placeholder waiting busy done bad copied manual lines invalid support size output".split(" ");
let t, worker, workerSource, timer, files = [], request = 0;
const input = $("json"), lang = $("lang"), picker = $("files"), model = $("name");
const limit = 5 * 1024 * 1024;
const example = {
  id: 1024, title: "Daybreak", year: 2026,
  artist: { name: "Mira", city: "Kyoto" },
  tracks: [
    { title: "First Light", seconds: 185 },
    { title: "Blue Hour", seconds: 212 }
  ], published: true
};

function localize() {
  const locale = navigator.language || "en";
  const key = /^zh-(tw|hk|mo|hant)/i.test(locale) ? "tw" : locale.split("-")[0];
  const parts = (messages[key] || messages.en).split("|");
  t = Object.fromEntries(keys.map((k, i) => [k, parts[i]]));
  document.documentElement.lang = messages[key] ? locale : "en";
  document.querySelectorAll("[data-i]").forEach(el => { el.textContent = t[el.dataset.i]; });
  picker.setAttribute("aria-label", t.output);
  input.placeholder = t.placeholder;
}
function state(type, text, hint = "") {
  $("right").dataset.state = type;
  $("status").textContent = text;
  $("hint").textContent = hint;
}
function reset() {
  clearTimeout(timer);
  request++;
  files = [];
  picker.replaceChildren();
  picker.hidden = true;
  $("filename").hidden = false;
  $("filename").textContent = lang.selectedOptions[0].textContent;
  $("copy").disabled = $("download").disabled = true;
  $("code").textContent = $("length").textContent = "";
}
function fail(error) {
  reset();
  state("bad", t.bad, String(error.message || error).slice(0, 480));
}

function highlight(code) {
  const pre = $("code");
  if (code.length > 100000) {
    pre.textContent = code;
    return;
  }
  const tokens = /(?<comment>\/\/[^\n]*|#[^\n]*)|(?<str>"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*')|(?<key>\b(?:import|public|private|final|case|enum|struct|class|var|let|function|def|from|interface|type|export|return|const|package|func|data|new|factory|extends|required|static|String|Int|Bool|Double|List|Map|number|string|boolean|true|false|null|void|int|bool)\b|@\w+)|(?<num>\b\d+(?:\.\d+)?\b)/g;
  let index = 0;
  const fragment = document.createDocumentFragment();
  for (const match of code.matchAll(tokens)) {
    const piece = document.createElement("span");
    piece.className = Object.keys(match.groups).find(key => match.groups[key] !== undefined);
    piece.textContent = match[0];
    fragment.append(code.slice(index, match.index), piece);
    index = match.index + match[0].length;
  }
  fragment.append(code.slice(index));
  pre.replaceChildren(fragment);
}
function render() {
  const [filename, code] = files[picker.selectedIndex];
  $("filename").textContent = filename;
  $("filename").hidden = files.length > 1;
  picker.hidden = files.length < 2;
  highlight(code);
  $("view").scrollTo(0, 0);
  $("length").textContent = code.trimEnd().split("\n").length + " " + t.lines;
  $("copy").disabled = $("download").disabled = false;
  state("ok", t.done);
}

async function generate(id) {
  try {
    if (!workerSource) {
      const raw = Uint8Array.from(atob($("engine").textContent), c => c.charCodeAt(0));
      const stream = new Blob([raw]).stream().pipeThrough(new DecompressionStream("gzip"));
      workerSource = new Blob([await new Response(stream).arrayBuffer()], {type: "text/javascript"});
    }
    if (request !== id) return;
    const url = URL.createObjectURL(workerSource);
    try { worker = new Worker(url); }
    finally { URL.revokeObjectURL(url); }
    worker.onerror = () => { if (id === request) fail(t.support); };
    worker.onmessage = ({data}) => {
      if (request !== data.request) return;
      worker.terminate();
      worker = null;
      if (data.error) return fail(data.error);
      files = data.files;
      files.forEach(([filename], i) => picker.add(new Option(filename, i)));
      render();
    };
    worker.postMessage({ request, lang: lang.value, name: model.value.trim(),
      sample: input.value, typesOnly: !$("only").hidden && $("types").checked });
  } catch (error) { if (request === id) fail(t.support + " " + error.message); }
}
function refresh() {
  reset();
  worker?.terminate();
  worker = null;
  $("only").hidden = ["rust", "schema"].includes(lang.value);
  const sample = input.value;
  const bytes = new Blob([sample]).size;
  $("inputInfo").textContent = bytes < 1024 ? bytes + " B" : (bytes / 1024).toFixed(1) + " KB";
  $("numbers").textContent = "";
  if (bytes > limit) return fail(t.size + " · 5 MB");
  const count = sample.split("\n").length;
  if (count <= 15000) $("numbers").textContent = Array.from({length: count}, (_, i) => i + 1).join("\n");
  $("numbers").scrollTop = input.scrollTop;
  if (!sample.trim()) return state("idle", t.waiting, t.placeholder);
  if (!/^[A-Za-z_][A-Za-z0-9_]*$/.test(model.value.trim())) return fail(t.invalid);
  state("busy", t.busy);
  timer = setTimeout(generate, 220, request);
}

// Keep number tokens intact, including IDs larger than Number.MAX_SAFE_INTEGER.
function formatJSON(text) {
  JSON.parse(text);
  const tokens = text.match(/"(?:[^"\\]|\\.)*"|[{}[\],:]|[^\s{}[\],:"]+/g);
  let depth = 0, result = "", prev = "";
  const line = () => "\n" + "  ".repeat(depth);
  for (const token of tokens) {
    if (token === "]" || token === "}") depth--;
    if (prev === "," || (prev === "{" && token !== "}") || (prev === "[" && token !== "]") ||
        (token === "}" && prev !== "{") || (token === "]" && prev !== "[")) result += line();
    result += token === ":" ? ": " : token;
    if (token === "[" || token === "{") depth++;
    if (result.length > limit || depth > 1024) throw Error(t.size);
    prev = token;
  }
  return result;
}
async function readFile(file) {
  if (!file) return;
  if (file.size > limit) return fail(t.size + " · 5 MB");
  const version = request;
  try {
    const text = await file.text();
    if (version !== request) return;
    input.value = text;
    model.value = file.name.replace(/\.json$/i, "").replace(/[^a-z0-9_]+/gi, "_")
      .replace(/^(\d)/, "_$1").slice(0, 80) || "Model";
    refresh();
  } catch (error) { fail(error); }
}
$("sample").onclick = () => {
  input.value = JSON.stringify(example, null, 2);
  model.value = "Album";
  refresh();
};
$("import").onclick = () => $("file").click();
$("file").onchange = event => { readFile(event.target.files[0]); event.target.value = ""; };
$("clear").onclick = () => { input.value = ""; refresh(); input.focus(); };
$("format").onclick = () => {
  if (!input.value.trim()) return;
  try { input.value = formatJSON(input.value); refresh(); }
  catch (error) { fail(error); }
};
$("copy").onclick = async () => {
  const [_, code] = files[picker.selectedIndex];
  try { await navigator.clipboard.writeText(code); state("ok", t.copied); }
  catch {
    const range = document.createRange();
    range.selectNodeContents($("code"));
    const selection = getSelection();
    selection.removeAllRanges();
    selection.addRange(range);
    state("idle", t.manual);
  }
};
$("download").onclick = () => {
  const [filename, code] = files[picker.selectedIndex];
  const link = document.createElement("a");
  link.download = filename.replace(/[<>:"/\\|?*\x00-\x1F]/g, "_");
  link.href = URL.createObjectURL(new Blob([code], {type:"text/plain;charset=utf-8"}));
  link.click();
  setTimeout(() => URL.revokeObjectURL(link.href), 30000);
};
$("license").onclick = () => $("notices").showModal();
input.oninput = model.oninput = lang.onchange = $("types").onchange = refresh;
input.onscroll = () => { $("numbers").scrollTop = input.scrollTop; };
picker.onchange = render;
window.ondragover = event => {
  if (!event.dataTransfer.types.includes("Files")) return;
  event.preventDefault();
  $("left").classList.add("drag");
};
window.ondragleave = () => $("left").classList.remove("drag");
window.ondrop = event => {
  event.preventDefault();
  $("left").classList.remove("drag");
  readFile(event.dataTransfer.files[0]);
};
window.onlanguagechange = () => { localize(); refresh(); };
localize();
$("sample").click();

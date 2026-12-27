import { getTargetLanguage, InputData, jsonInputForTargetLanguage, quicktypeMultiFile } from "quicktype-core";

self.onmessage = async ({ data: { request, lang, name, sample, typesOnly } }) => {
  try {
    // Validate strictly but pass the original text to quicktype to preserve number spelling.
    JSON.parse(sample);
    const json = jsonInputForTargetLanguage(lang);
    await json.addSource({ name, samples: [sample] });
    const inputData = new InputData();
    inputData.addInput(json);
    const extension = lang === "schema" ? "schema.json" : getTargetLanguage(lang).extension;
    const rendererOptions = lang === "swift" ? { initializers: false, "coding-keys": false } : {};
    if (typesOnly) rendererOptions["just-types"] = true;
    const result = await quicktypeMultiFile({
      lang, inputData, rendererOptions, outputFilename: name + "." + extension
    });
    const files = Array.from(result, ([filename, file]) => [filename, file.lines.join("\n")]);
    self.postMessage({ request, files });
  } catch (error) {
    self.postMessage({ request, error: String(error.message || error).slice(0, 480) });
  }
};

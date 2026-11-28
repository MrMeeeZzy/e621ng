import { afterEach, expect, it, vi } from "vitest";
import JSZip from "jszip";

afterEach(() => {
  document.body.innerHTML = "";
  document.head.innerHTML = "";
  vi.unstubAllGlobals();
  vi.restoreAllMocks();
});

it("previews a chosen image with a CSP-compatible data URL", async () => {
  document.body.innerHTML = `
    <a class="translation-page-link is-current" href="/pool_translations/1/manage?post_id=1"
       data-post-id="1" data-page-number="1" data-original-url="/original.png">
      <span class="translation-card-translation"></span><small class="translation-card-status"></small></a>
    <h3 id="translation-selected-heading"></h3><h4 id="translation-original-heading"></h4>
    <h4 id="translation-translated-heading" data-language="RU"></h4>
    <img id="translation-original-preview"><img id="translation-stored-preview"><img id="translation-local-preview">
    <p id="translation-original-empty"></p><p id="translation-preview-empty"></p>
    <p id="translation-local-preview-note"></p><p id="translation-upload-feedback"></p>
    <div id="translation-dropzone"><input id="image" type="file"></div>`;
  const input = document.querySelector<HTMLInputElement>("#image")!;
  Object.defineProperty(input, "files", { configurable: true, writable: true, value: [] });
  vi.stubGlobal("DataTransfer", class {
    files: File[] = [];
    items = { add: (file: File) => this.files.push(file) };
  });

  vi.resetModules();
  await import("../../../entrypoints/v_pool-translations_manage");
  document.dispatchEvent(new Event("DOMContentLoaded"));
  input.files = [new File([new Uint8Array([137, 80, 78, 71])], "page.png", { type: "image/png" })] as unknown as FileList;
  input.dispatchEvent(new Event("change"));

  await vi.waitFor(() => expect(document.querySelector<HTMLImageElement>("#translation-local-preview")?.src).toMatch(/^data:image\/png;base64,/));
  expect(document.querySelector<HTMLImageElement>("#translation-local-preview")?.hidden).toBe(false);
  expect(document.querySelector(".translation-card-translation")?.getAttribute("src")).toMatch(/^data:image\/png;base64,/);
});

it("switches comic pages and upload target without reloading", async () => {
  document.body.innerHTML = `
    <nav>
      <a class="translation-page-link is-current" href="/pool_translations/1/manage?post_id=1"
         data-post-id="1" data-page-number="1" data-original-url="/original-1.png"
         data-original-post-url="/posts/1" data-translation-url="/translated-1.png"
         data-rating="S" data-original-tags="comic" data-translation-details="100 × 100">
        <span class="translation-card-translation"></span><small class="translation-card-status"></small>
      </a>
      <a class="translation-page-link" href="/pool_translations/1/manage?post_id=2"
         data-post-id="2" data-page-number="2" data-original-url="/original-2.png"
         data-original-post-url="/posts/2" data-translation-url=""
         data-rating="Q" data-original-tags="comic dialogue">
        <span class="translation-card-translation"></span><small class="translation-card-status"></small>
      </a>
    </nav>
    <button id="translation-prev-page"></button><button id="translation-next-page"></button>
    <h3 id="translation-selected-heading"></h3><h4 id="translation-original-heading"></h4>
    <h4 id="translation-translated-heading" data-language="RU"></h4>
    <span id="translation-original-rating"></span><span id="translation-original-tags"></span>
    <span id="translation-stored-details"></span><a id="translation-original-link"></a>
    <img id="translation-original-preview"><p id="translation-original-empty"></p>
    <img id="translation-stored-preview"><img id="translation-local-preview">
    <p id="translation-preview-empty"></p><p id="translation-local-preview-note"></p>
    <p id="translation-upload-feedback"></p><input name="post_id" value="1">`;

  vi.resetModules();
  await import("../../../entrypoints/v_pool-translations_manage");
  document.dispatchEvent(new Event("DOMContentLoaded"));

  const cards = document.querySelectorAll<HTMLAnchorElement>(".translation-page-link");
  cards[1].click();
  expect(document.querySelector("#translation-selected-heading")?.textContent).toContain("Page 2 of 2 · Post #2 → #2-RU");
  expect(document.querySelector<HTMLInputElement>("input[name='post_id']")?.value).toBe("2");
  expect(document.querySelector<HTMLImageElement>("#translation-original-preview")?.getAttribute("src")).toBe("/original-2.png");
  expect(document.querySelector("#translation-preview-empty")?.hasAttribute("hidden")).toBe(false);
  expect(cards[1].classList.contains("is-current")).toBe(true);
  expect(document.querySelector<HTMLButtonElement>("#translation-next-page")?.disabled).toBe(true);

  document.querySelector<HTMLButtonElement>("#translation-prev-page")?.click();
  expect(document.querySelector<HTMLInputElement>("input[name='post_id']")?.value).toBe("1");
  expect(document.querySelector<HTMLImageElement>("#translation-stored-preview")?.getAttribute("src")).toBe("/translated-1.png");
});

it("shows the upload button when an ongoing published Pool gains a new page", async () => {
  document.body.innerHTML = `
    <a class="translation-page-link is-current" href="/pool_translations/6/manage?post_id=1"
       data-post-id="1" data-page-number="1" data-original-url="/original-1.png" data-translation-url="/translated-1.png">
      <span class="translation-card-translation"></span><small class="translation-card-status"></small></a>
    <a class="translation-page-link" href="/pool_translations/6/manage?post_id=2"
       data-post-id="2" data-page-number="2" data-original-url="/original-2.png">
      <span class="translation-card-translation"></span><small class="translation-card-status"></small></a>
    <h4 id="translation-translated-heading" data-language="RU"></h4>
    <img id="translation-original-preview"><img id="translation-stored-preview"><img id="translation-local-preview">
    <form class="translation-upload-form" data-published="true" hidden>
      <input name="post_id" value="1"><input id="image" type="file"><input id="translation-upload-submit" type="submit">
    </form>
    <p id="translation-published-page-note"></p>`;
  Object.defineProperty(document.querySelector<HTMLInputElement>("#image")!, "files", { configurable: true, writable: true, value: [] });
  vi.stubGlobal("DataTransfer", class {
    files: File[] = [];
    items = { add: (file: File) => this.files.push(file) };
  });

  vi.resetModules();
  await import("../../../entrypoints/v_pool-translations_manage");
  document.dispatchEvent(new Event("DOMContentLoaded"));
  const form = document.querySelector<HTMLFormElement>(".translation-upload-form")!;
  expect(form.hidden).toBe(true);

  document.querySelectorAll<HTMLAnchorElement>(".translation-page-link")[1].click();
  expect(form.hidden).toBe(false);
  expect(document.querySelector<HTMLInputElement>("#translation-upload-submit")?.value).toBe("Upload image");
  expect(document.querySelector<HTMLInputElement>("input[name='post_id']")?.value).toBe("2");
  expect(document.querySelector<HTMLElement>("#translation-published-page-note")?.hidden).toBe(true);
});

it("saves images staged on two comic pages before leaving the form", async () => {
  document.head.innerHTML = "<meta name=\"csrf-token\" content=\"test-token\">";
  document.body.innerHTML = `
    <a class="translation-page-link is-current" href="/pool_translations/6/manage?post_id=1"
       data-post-id="1" data-page-number="1" data-original-url="/original-1.png">
      <span class="translation-card-translation"></span><small class="translation-card-status"></small></a>
    <a class="translation-page-link" href="/pool_translations/6/manage?post_id=2"
       data-post-id="2" data-page-number="2" data-original-url="/original-2.png">
      <span class="translation-card-translation"></span><small class="translation-card-status"></small></a>
    <h4 id="translation-translated-heading" data-language="RU"></h4>
    <img id="translation-original-preview"><img id="translation-stored-preview"><img id="translation-local-preview">
    <p id="translation-upload-feedback"></p>
    <form class="translation-upload-form" action="/pool_translations/6/add_page">
      <input name="post_id" value="1"><input id="image" type="file" required>
      <input id="translation-upload-submit" type="submit" value="Upload image">
    </form>`;
  const input = document.querySelector<HTMLInputElement>("#image")!;
  Object.defineProperty(input, "files", { configurable: true, writable: true, value: [] });
  vi.stubGlobal("DataTransfer", class {
    files: File[] = [];
    items = { add: (file: File) => this.files.push(file) };
  });
  const requests: string[] = [];
  vi.stubGlobal("fetch", vi.fn(async (_url: string, options: RequestInit) => {
    const body = options.body as FormData;
    const postId = String(body.get("post_id"));
    requests.push(postId);
    return { ok: true, json: async () => ({ image_url: `/images/${postId}.png` }) };
  }));

  vi.resetModules();
  await import("../../../entrypoints/v_pool-translations_manage");
  document.dispatchEvent(new Event("DOMContentLoaded"));
  input.files = [new File(["one"], "17.png", { type: "image/png" })] as unknown as FileList;
  input.dispatchEvent(new Event("change"));
  await vi.waitFor(() => expect(document.querySelectorAll(".translation-card-translation.is-staged").length).toBe(1));
  document.querySelectorAll<HTMLAnchorElement>(".translation-page-link")[1].click();
  input.files = [new File(["two"], "18.png", { type: "image/png" })] as unknown as FileList;
  input.dispatchEvent(new Event("change"));
  await vi.waitFor(() => expect(document.querySelector<HTMLInputElement>("#translation-upload-submit")?.value).toBe("Save all 2 selected pages"));

  const form = document.querySelector<HTMLFormElement>(".translation-upload-form")!;
  expect(form.dispatchEvent(new Event("submit", { bubbles: true, cancelable: true }))).toBe(false);
  await vi.waitFor(() => expect(requests).toEqual(["1", "2"]));
  expect(document.querySelectorAll(".translation-card-translation.is-staged").length).toBe(0);
  expect(document.querySelector("#translation-upload-feedback")?.textContent).toContain("All 2 selected pages saved");
});

it("shows the selected translation text language as metadata", async () => {
  document.body.innerHTML = `
    <a class="translation-page-link is-current" href="/pool_translations/new?pool_id=1&post_id=1"
       data-post-id="1" data-page-number="1" data-original-url="/original.png">
      <span class="translation-card-translation"></span><small class="translation-card-status"></small></a>
    <select id="pool_translation_language" data-text-tags='{"RU":"russian_text","ES":"spanish_text"}'>
      <option value="">Choose a language</option><option value="RU">Russian</option><option value="ES">Spanish</option>
    </select>
    <h4 id="translation-translated-heading" data-language=""></h4>
    <strong id="translation-text-tag"></strong>
    <img id="translation-original-preview"><img id="translation-stored-preview"><img id="translation-local-preview">`;

  vi.resetModules();
  await import("../../../entrypoints/v_pool-translations_manage");
  document.dispatchEvent(new Event("DOMContentLoaded"));

  const select = document.querySelector<HTMLSelectElement>("#pool_translation_language")!;
  expect(document.querySelector("#translation-text-tag")?.textContent).toBe("Choose a language");
  select.value = "RU";
  select.dispatchEvent(new Event("change"));
  expect(document.querySelector("#translation-text-tag")?.textContent).toBe("russian_text");
  select.value = "ES";
  select.dispatchEvent(new Event("change"));
  expect(document.querySelector("#translation-text-tag")?.textContent).toBe("spanish_text");
});

it("sorts ZIP pages naturally and shows matches before saving", async () => {
  const cards = [1, 2, 3].map(id => `<a class="translation-page-link${id === 1 ? " is-current" : ""}"
    href="/pool_translations/1/manage?post_id=${id}" data-post-id="${id}" data-page-number="${id}"
    data-original-url="/original-${id}.png" data-original-post-url="/posts/${id}" data-rating="S">
    <span class="translation-card-translation"></span><small class="translation-card-status"></small></a>`).join("");
  document.body.innerHTML = `
    <nav>${cards}</nav><h3 id="translation-selected-heading"></h3>
    <h4 id="translation-original-heading"></h4><h4 id="translation-translated-heading" data-language="RU"></h4>
    <img id="translation-original-preview"><p id="translation-original-empty"></p>
    <img id="translation-stored-preview"><img id="translation-local-preview">
    <p id="translation-preview-empty"></p><p id="translation-local-preview-note"></p>
    <input id="translation-batch-input" type="file" multiple>
    <input id="translation-archive-input" type="file"><p id="translation-archive-feedback"></p>
    <div id="translation-archive-review" hidden><div id="translation-archive-matches"></div>
    <button id="translation-archive-save"></button></div>`;
  Object.defineProperty(URL, "createObjectURL", { configurable: true, value: vi.fn(() => "blob:preview") });
  Object.defineProperty(URL, "revokeObjectURL", { configurable: true, value: vi.fn() });
  const zip = new JSZip();
  zip.file("10.png", new Uint8Array([1]));
  zip.file("2.png", new Uint8Array([2]));
  zip.file("1.png", new Uint8Array([3]));
  const archive = await zip.generateAsync({ type: "uint8array" });
  Object.defineProperty(archive, "size", { value: archive.byteLength });
  const archiveInput = document.querySelector<HTMLInputElement>("#translation-archive-input")!;
  Object.defineProperty(archiveInput, "files", { configurable: true, value: [archive] });

  vi.resetModules();
  await import("../../../entrypoints/v_pool-translations_manage");
  document.dispatchEvent(new Event("DOMContentLoaded"));
  archiveInput.dispatchEvent(new Event("change"));

  await vi.waitFor(() => expect(document.querySelectorAll(".translation-archive-match").length).toBe(3));
  expect(Array.from(document.querySelectorAll(".translation-archive-match > span")).map(item => item.textContent)).toEqual(["1.png", "2.png", "10.png"]);
  expect(Array.from(document.querySelectorAll<HTMLSelectElement>(".translation-archive-match select")).map(item => item.value)).toEqual(["1", "2", "3"]);
  expect(document.querySelector<HTMLElement>("#translation-archive-review")?.hidden).toBe(false);
  expect(document.querySelector<HTMLButtonElement>("#translation-archive-save")?.disabled).toBe(false);

  const selects = document.querySelectorAll<HTMLSelectElement>(".translation-archive-match select");
  selects[1].value = "1";
  selects[1].dispatchEvent(new Event("change"));
  expect(document.querySelector<HTMLButtonElement>("#translation-archive-save")?.disabled).toBe(true);
  expect(document.querySelector("#translation-archive-feedback")?.textContent).toContain("different original page");

  const batchInput = document.querySelector<HTMLInputElement>("#translation-batch-input")!;
  Object.defineProperty(batchInput, "files", { configurable: true, value: [
    new File(["second"], "18.png", { type: "image/png" }),
    new File(["first"], "17.png", { type: "image/png" }),
  ] });
  batchInput.dispatchEvent(new Event("change"));
  await vi.waitFor(() => expect(Array.from(document.querySelectorAll(".translation-archive-match > span")).map(item => item.textContent)).toEqual(["17.png", "18.png"]));
  expect(Array.from(document.querySelectorAll<HTMLSelectElement>(".translation-archive-match select")).map(item => item.value)).toEqual(["1", "2"]);
  expect(document.querySelector<HTMLButtonElement>("#translation-archive-save")?.disabled).toBe(false);
});

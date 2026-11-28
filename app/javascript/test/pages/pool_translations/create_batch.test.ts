import JSZip from "jszip";
import { afterEach, expect, it, vi } from "vitest";

afterEach(() => {
  document.body.innerHTML = "";
  vi.unstubAllGlobals();
});

it("creates a draft with the first ZIP page, then sends later pages to that draft", async () => {
  document.body.innerHTML = `
    <meta name="csrf-token" content="test-token">
    <form class="translation-upload-form" action="/pool_translations" data-create-draft="true">
      <input id="pool_translation_pool_id" value="1">
      <select id="pool_translation_language"><option value="RU" selected>Russian</option></select>
    </form>
    <nav>
      <a class="translation-page-link is-current" href="/pool_translations/new?pool_id=1&post_id=1"
         data-post-id="1" data-page-number="1" data-original-url="/original-1.png">
         <span class="translation-card-translation"></span><small class="translation-card-status"></small></a>
      <a class="translation-page-link" href="/pool_translations/new?pool_id=1&post_id=2"
         data-post-id="2" data-page-number="2" data-original-url="/original-2.png">
         <span class="translation-card-translation"></span><small class="translation-card-status"></small></a>
    </nav>
    <h3 id="translation-selected-heading"></h3><h4 id="translation-original-heading"></h4>
    <h4 id="translation-translated-heading" data-language=""></h4>
    <img id="translation-original-preview"><img id="translation-local-preview"><img id="translation-stored-preview">
    <p id="translation-original-empty"></p><p id="translation-preview-empty"></p>
    <input id="translation-archive-input" type="file"><p id="translation-archive-feedback"></p>
    <div id="translation-archive-review" hidden><div id="translation-archive-matches"></div>
      <button id="translation-archive-save" type="button"></button></div>`;
  vi.stubGlobal("URL", Object.assign(class extends URL {}, {
    createObjectURL: vi.fn(() => "blob:preview"), revokeObjectURL: vi.fn(),
  }));
  const fetchMock = vi.fn()
    .mockResolvedValueOnce({ ok: true, json: async () => ({
      image_url: "/pool_translation_pages/1/image", add_page_url: "/pool_translations/7/add_page", manage_url: "/pool_translations/7/manage",
    }) })
    .mockResolvedValueOnce({ ok: false, json: async () => ({ error: "Example upload error" }) });
  vi.stubGlobal("fetch", fetchMock);
  const zip = new JSZip();
  zip.file("2.png", new Uint8Array([2]));
  zip.file("1.png", new Uint8Array([1]));
  const archive = await zip.generateAsync({ type: "uint8array" });
  Object.defineProperty(archive, "size", { value: archive.byteLength });
  const archiveInput = document.querySelector<HTMLInputElement>("#translation-archive-input")!;
  Object.defineProperty(archiveInput, "files", { configurable: true, value: [archive] });

  vi.resetModules();
  await import("../../../entrypoints/v_pool-translations_manage");
  document.dispatchEvent(new Event("DOMContentLoaded"));
  archiveInput.dispatchEvent(new Event("change"));
  await vi.waitFor(() => expect(document.querySelectorAll(".translation-archive-match").length).toBe(2));
  document.querySelector<HTMLButtonElement>("#translation-archive-save")!.click();
  await vi.waitFor(() => expect(fetchMock).toHaveBeenCalledTimes(2));

  expect(fetchMock.mock.calls[0][0]).toContain("/pool_translations");
  expect((fetchMock.mock.calls[0][1].body as FormData).get("pool_translation[language]")).toBe("RU");
  expect((fetchMock.mock.calls[0][1].body as FormData).get("post_id")).toBe("1");
  expect(fetchMock.mock.calls[1][0]).toBe("/pool_translations/7/add_page");
  expect((fetchMock.mock.calls[1][1].body as FormData).get("post_id")).toBe("2");
  expect(document.querySelector<HTMLFormElement>(".translation-upload-form")?.dataset.createDraft).toBe("false");
  expect(document.querySelector<HTMLAnchorElement>("#translation-archive-feedback a")?.getAttribute("href")).toBe("/pool_translations/7/manage");
});

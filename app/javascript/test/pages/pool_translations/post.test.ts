import { afterEach, expect, it, vi } from "vitest";

afterEach(() => {
  document.body.innerHTML = "";
});

it("resizes a translated image without Pool navigation", async () => {
  document.body.innerHTML = `
    <div class="translated-post">
      <img id="image" class="fit-window" src="/pool_translation_pages/1/image">
      <select id="translation-image-resize-selector">
        <option value="original">Original</option><option value="fit" selected>Fit</option>
        <option value="fitv">Fit vertical</option><option value="sample">Sample</option>
      </select>
    </div>`;

  vi.resetModules();
  await import("../../../entrypoints/v_pool-translations_post");
  document.dispatchEvent(new Event("DOMContentLoaded"));

  const image = document.querySelector<HTMLImageElement>("#image")!;
  const size = document.querySelector<HTMLSelectElement>("#translation-image-resize-selector")!;
  size.value = "fitv";
  size.dispatchEvent(new Event("change"));
  expect(image.classList.contains("fit-window-vertical")).toBe(true);
  size.value = "sample";
  size.dispatchEvent(new Event("change"));
  expect(image.classList.contains("translation-sample")).toBe(true);
  size.value = "original";
  size.dispatchEvent(new Event("change"));
  expect(image.className).toBe("");
});

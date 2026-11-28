import { afterEach, expect, it, vi } from "vitest";

afterEach(() => {
  document.body.innerHTML = "";
});

it("filters language names entered with Latin letters while preserving the selected code", async () => {
  document.body.innerHTML = `
    <div><input id="pool_translation_language_search" type="search" aria-expanded="false">
      <ul id="pool-language-suggestions" hidden></ul></div>
    <select id="pool_translation_language">
      <option value="">Choose a language</option>
      <option value="FR">French (français)</option>
      <option value="RU">Russian (русский)</option>
      <option value="ES">Spanish (español)</option>
    </select>
    <span id="pool-language-search-status"></span>`;

  vi.resetModules();
  await import("../../../entrypoints/v_pool-translations_new");
  document.dispatchEvent(new Event("DOMContentLoaded"));

  const search = document.querySelector<HTMLInputElement>("#pool_translation_language_search")!;
  const select = document.querySelector<HTMLSelectElement>("#pool_translation_language")!;
  const suggestions = document.querySelector<HTMLUListElement>("#pool-language-suggestions")!;
  search.value = "r";
  search.dispatchEvent(new Event("input"));
  expect(suggestions.hidden).toBe(true);
  expect(select.options.length).toBe(4);

  search.value = "rUsSiAn";
  search.dispatchEvent(new Event("input"));
  expect(Array.from(select.options).map(option => option.value)).toEqual(["", "RU"]);
  expect(suggestions.hidden).toBe(false);
  expect(suggestions.textContent).toContain("Russian (русский)");
  suggestions.querySelector("li")!.click();
  expect(select.value).toBe("RU");
  expect(search.value).toBe("Russian (русский)");
  expect(suggestions.hidden).toBe(true);

  search.value = "RUS";
  search.dispatchEvent(new Event("input"));
  expect(select.value).toBe("RU");
  expect(document.querySelector("#pool-language-search-status")?.textContent).toBe("1 language found");

  search.value = "sp";
  search.dispatchEvent(new Event("input"));
  search.dispatchEvent(new KeyboardEvent("keydown", { key: "ArrowDown", bubbles: true, cancelable: true }));
  expect(search.getAttribute("aria-activedescendant")).toBe("pool-language-suggestion-ES");
  search.dispatchEvent(new KeyboardEvent("keydown", { key: "Enter", bubbles: true, cancelable: true }));
  expect(select.value).toBe("ES");
  expect(suggestions.hidden).toBe(true);

  search.value = "xyz";
  search.dispatchEvent(new Event("input"));
  expect(select.value).toBe("");
  expect(select.options[1].disabled).toBe(true);
  expect(select.options[1].textContent).toBe("No matching languages");
  expect(suggestions.textContent).toBe("No matching languages");
});

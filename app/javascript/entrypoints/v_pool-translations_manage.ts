import JSZip from "jszip";
import State from "@/utility/StateUtils";

type StagedImage = { file: File; url: string };
type ArchiveMatch = { file: File; url: string; targetId: string };

State.onReady(() => {
  const cards = Array.from(document.querySelectorAll<HTMLAnchorElement>(".translation-page-link"));
  const input = document.querySelector<HTMLInputElement>("#image");
  const local = document.querySelector<HTMLImageElement>("#translation-local-preview");
  const stored = document.querySelector<HTMLImageElement>("#translation-stored-preview");
  const original = document.querySelector<HTMLImageElement>("#translation-original-preview");
  const feedback = document.querySelector<HTMLElement>("#translation-upload-feedback");
  const archiveInput = document.querySelector<HTMLInputElement>("#translation-archive-input");
  const batchInput = document.querySelector<HTMLInputElement>("#translation-batch-input");
  const archiveFeedback = document.querySelector<HTMLElement>("#translation-archive-feedback");
  const review = document.querySelector<HTMLElement>("#translation-archive-review");
  const matches = document.querySelector<HTMLElement>("#translation-archive-matches");
  const save = document.querySelector<HTMLButtonElement>("#translation-archive-save");
  if (!cards.length || !local || !stored || !original) return;

  const types: Record<string, string> = { png: "image/png", jpg: "image/jpeg", jpeg: "image/jpeg", webp: "image/webp", gif: "image/gif" };
  const imageDataUrl = (file: Blob): Promise<string> => new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(String(reader.result));
    reader.onerror = () => reject(new Error("Could not preview the selected image."));
    reader.readAsDataURL(file);
  });
  const staged = new Map<string, StagedImage>();
  let archiveItems: ArchiveMatch[] = [];
  let selected = cards.find(card => card.classList.contains("is-current")) ?? cards[0];
  const language = () => document.querySelector<HTMLElement>("#translation-translated-heading")?.dataset.language
    || document.querySelector<HTMLSelectElement>("#pool_translation_language")?.value || "";
  const languageSelect = document.querySelector<HTMLSelectElement>("#pool_translation_language");
  const textTags = languageSelect ? JSON.parse(languageSelect.dataset.textTags ?? "{}") as Record<string, string> : {};
  const find = <T extends HTMLElement>(selector: string): T | null => document.querySelector<T>(selector);
  const put = (selector: string, value: string) => {
    const target = find(selector);
    if (target) target.textContent = value;
  };
  const cardFor = (id: string) => cards.find(card => card.dataset.postId === id);

  function show (card: HTMLAnchorElement, changeUrl = true): void {
    selected = card;
    cards.forEach(item => {
      item.classList.toggle("is-current", item === card);
      if (item === card) item.setAttribute("aria-current", "page");
      else item.removeAttribute("aria-current");
    });
    const id = card.dataset.postId ?? "";
    const number = card.dataset.pageNumber ?? "";
    const code = language();
    const index = cards.indexOf(card);
    const previous = find<HTMLButtonElement>("#translation-prev-page");
    const next = find<HTMLButtonElement>("#translation-next-page");
    if (previous) previous.disabled = index === 0;
    if (next) next.disabled = index === cards.length - 1;
    put("#translation-selected-heading", `Page ${number} of ${cards.length} · Post #${id} → #${id}${code ? `-${code}` : ""}`);
    put("#translation-original-heading", `Original · Post #${id}`);
    put("#translation-translated-heading", `Translation · Post #${id}${code ? `-${code}` : ""}`);
    if (languageSelect) put("#translation-text-tag", code ? textTags[code] ?? code : "Choose a language");
    document.querySelectorAll<HTMLElement>(".translation-card-language").forEach(item => { item.textContent = code || "language"; });
    put("#translation-original-rating", card.dataset.rating ?? "");
    document.querySelectorAll<HTMLElement>(".translation-tag-page").forEach(page => {
      page.hidden = page.dataset.postId !== id;
    });
    put("#translation-stored-details", card.dataset.translationDetails ?? "");
    const link = find<HTMLAnchorElement>("#translation-original-link");
    if (link) link.href = card.dataset.originalPostUrl ?? "#";
    original.src = card.dataset.originalUrl ?? "";
    original.alt = `Original page ${number}`;
    original.hidden = !card.dataset.originalUrl;
    const originalEmpty = find("#translation-original-empty");
    if (originalEmpty) originalEmpty.hidden = Boolean(card.dataset.originalUrl);
    stored.src = card.dataset.translationUrl ?? "";
    stored.alt = `Translated page ${number}`;
    const preview = staged.get(id);
    const uploadForm = find<HTMLFormElement>(".translation-upload-form");
    const publishedPage = uploadForm?.dataset.published === "true" && Boolean(card.dataset.translationUrl);
    if (uploadForm) uploadForm.hidden = publishedPage;
    const publishedNote = find("#translation-published-page-note");
    if (publishedNote) publishedNote.hidden = !publishedPage;
    local.src = preview?.url ?? "";
    local.alt = `Selected translation preview for page ${number}`;
    local.hidden = !preview;
    stored.hidden = Boolean(preview) || !card.dataset.translationUrl;
    const empty = find("#translation-preview-empty");
    if (empty) empty.hidden = Boolean(preview || card.dataset.translationUrl);
    const note = find("#translation-local-preview-note");
    if (note) note.hidden = !preview;
    const hiddenId = find<HTMLInputElement | HTMLSelectElement>("input[name='post_id'], select[name='post_id']");
    if (hiddenId) hiddenId.value = id;
    const label = find<HTMLLabelElement>("#translation-drop-label");
    if (label) label.textContent = card.dataset.translationUrl ? "Drop a replacement image here" : "Drop the translated image here";
    const submit = find<HTMLInputElement>("#translation-upload-submit");
    if (submit) submit.value = staged.size > 1
      ? `Save all ${staged.size} selected pages`
      : find<HTMLFormElement>(".translation-upload-form")?.dataset.createDraft === "true"
        ? "Upload first page and create draft"
        : card.dataset.translationUrl ? "Replace image" : "Upload image";
    if (input) {
      const transfer = new DataTransfer();
      if (preview) transfer.items.add(preview.file);
      input.files = transfer.files;
    }
    if (feedback) feedback.textContent = staged.size > 1
      ? `${staged.size} pages selected. Save them together or review each preview below.`
      : preview ? `${preview.file.name} selected. Upload the image to save it.` : "";
    if (changeUrl) history.replaceState(null, "", card.href);
  }

  function updateThumbnail (card: HTMLAnchorElement): void {
    const current = card.querySelector<HTMLElement>(".translation-card-translation");
    if (!current) return;
    const preview = staged.get(card.dataset.postId ?? "");
    const url = preview?.url ?? card.dataset.translationUrl;
    const replacement = url ? document.createElement("img") : document.createElement("span");
    replacement.className = `translation-card-translation${preview ? " is-staged" : url ? "" : " translation-card-empty"}`;
    if (replacement instanceof HTMLImageElement) {
      replacement.src = url ?? "";
      replacement.alt = `Translated page ${card.dataset.pageNumber}`;
    } else replacement.textContent = "No translation";
    current.replaceWith(replacement);
    const status = card.querySelector<HTMLElement>(".translation-card-status");
    if (status) status.textContent = preview ? "Ready to upload" : url ? "Translation uploaded" : "Needs translation";
  }

  function stage (id: string, file: File, url: string): void {
    if (archiveItems.length) {
      clearArchive();
      if (archiveFeedback) archiveFeedback.textContent = "ZIP review cleared after selecting an individual image.";
    }
    staged.set(id, { file, url });
    const card = cardFor(id);
    if (card) {
      updateThumbnail(card);
      if (selected === card) show(card);
    }
  }

  cards.forEach(card => card.addEventListener("click", event => {
    if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey || event.button !== 0) return;
    event.preventDefault();
    show(card);
  }));
  find<HTMLButtonElement>("#translation-prev-page")?.addEventListener("click", () => {
    const previous = cards[cards.indexOf(selected) - 1];
    if (previous) show(previous);
  });
  find<HTMLButtonElement>("#translation-next-page")?.addEventListener("click", () => {
    const next = cards[cards.indexOf(selected) + 1];
    if (next) show(next);
  });
  show(selected, false);
  find<HTMLSelectElement>("#pool_translation_language")?.addEventListener("change", () => show(selected, false));
  find<HTMLSelectElement>("select[name='post_id']")?.addEventListener("change", event => {
    const card = cardFor((event.target as HTMLSelectElement).value);
    if (card) show(card);
  });
  input?.addEventListener("change", async () => {
    const file = input.files?.[0];
    if (!file) return;
    if (!Object.values(types).includes(file.type) || file.size > 20 * 1024 * 1024) {
      if (feedback) feedback.textContent = "Choose a PNG, JPEG, WebP or GIF image up to 20 MB.";
      input.value = "";
      return;
    }
    const id = selected.dataset.postId ?? "";
    try {
      stage(id, file, await imageDataUrl(file));
    } catch (error) {
      if (feedback) feedback.textContent = error instanceof Error ? error.message : "Could not preview image.";
    }
  });
  for (const target of [find("#translation-dropzone"), local.parentElement].filter((item): item is HTMLElement => item instanceof HTMLElement)) {
    target.addEventListener("dragover", event => {
      if (!event.dataTransfer?.types.includes("Files")) return;
      if (find<HTMLFormElement>(".translation-upload-form")?.hidden) return;
      event.preventDefault();
      event.dataTransfer.dropEffect = "copy";
      target.classList.add("is-dragover");
    });
    target.addEventListener("dragleave", () => target.classList.remove("is-dragover"));
    target.addEventListener("drop", async event => {
      event.preventDefault();
      target.classList.remove("is-dragover");
      if (find<HTMLFormElement>(".translation-upload-form")?.hidden) return;
      const files = event.dataTransfer?.files;
      if (!files?.length) return;
      if (files.length > 1) {
        if (find<HTMLFormElement>(".translation-upload-form")?.dataset.published === "true") {
          if (feedback) feedback.textContent = "Select one new page at a time for a published translation.";
          return;
        }
        await reviewFiles(Array.from(files));
        find("#translation-archive-review")?.scrollIntoView({ block: "nearest" });
        return;
      }
      if (!Object.values(types).includes(files[0].type)) {
        if (feedback) feedback.textContent = "Drop a PNG, JPEG, WebP or GIF image.";
        return;
      }
      const id = selected.dataset.postId ?? "";
      try {
        stage(id, files[0], await imageDataUrl(files[0]));
      } catch (error) {
        if (feedback) feedback.textContent = error instanceof Error ? error.message : "Could not preview image.";
      }
    });
  }

  function clearArchive (): void {
    for (const [id, preview] of staged) if (archiveItems.some(item => item.url === preview.url)) staged.delete(id);
    archiveItems = [];
    matches?.replaceChildren();
    if (review) review.hidden = true;
    cards.forEach(updateThumbnail);
    show(selected, false);
  }
  function syncArchive (): void {
    for (const [id, preview] of staged) if (archiveItems.some(item => item.url === preview.url)) staged.delete(id);
    archiveItems.forEach(item => staged.set(item.targetId, { file: item.file, url: item.url }));
    cards.forEach(updateThumbnail);
    show(selected, false);
    const duplicate = new Set(archiveItems.map(item => item.targetId)).size !== archiveItems.length;
    if (save) save.disabled = duplicate;
    if (archiveFeedback) archiveFeedback.textContent = duplicate ? "Each ZIP image must match a different original page." : `${archiveItems.length} pages matched. Compare each pair, then save.`;
  }
  function renderMatches (): void {
    if (!matches) return;
    matches.replaceChildren();
    archiveItems.forEach(item => {
      const row = document.createElement("div");
      row.className = "translation-archive-match";
      const originalImage = document.createElement("img");
      const translatedImage = document.createElement("img");
      translatedImage.src = item.url;
      translatedImage.alt = `Preview of ${item.file.name}`;
      const select = document.createElement("select");
      select.setAttribute("aria-label", `Original page for ${item.file.name}`);
      cards.forEach(card => select.add(new Option(`Page ${card.dataset.pageNumber} · Post #${card.dataset.postId}`, card.dataset.postId ?? "")));
      select.value = item.targetId;
      const refresh = () => {
        const card = cardFor(item.targetId);
        originalImage.src = card?.dataset.originalUrl ?? "";
        originalImage.alt = `Original page ${card?.dataset.pageNumber ?? ""}`;
      };
      const comparePage = () => {
        const card = cardFor(item.targetId);
        if (card) show(card);
      };
      refresh();
      originalImage.addEventListener("click", comparePage);
      translatedImage.addEventListener("click", comparePage);
      select.addEventListener("change", () => {
        item.targetId = select.value;
        refresh();
        syncArchive();
        const card = cardFor(item.targetId);
        if (card) show(card);
      });
      const name = document.createElement("span");
      name.textContent = item.file.name;
      const compare = document.createElement("button");
      compare.type = "button";
      compare.textContent = "Compare";
      compare.addEventListener("click", comparePage);
      const pair = document.createElement("div");
      pair.className = "translation-archive-pair";
      pair.append(originalImage, translatedImage);
      row.append(name, select, compare, pair);
      matches.append(row);
    });
  }
  async function reviewFiles (files: File[]): Promise<void> {
    clearArchive();
    staged.clear();
    cards.forEach(updateThumbnail);
    show(selected, false);
    try {
      if (!files.length) throw new Error("Choose translated images first.");
      if (files.length > cards.length) throw new Error(`This Pool has only ${cards.length} original pages. You selected ${files.length} images.`);
      files.sort((a, b) => new Intl.Collator("en", { numeric: true, sensitivity: "base" }).compare(a.name, b.name));
      for (const [index, file] of files.entries()) {
        if (!Object.values(types).includes(file.type)) throw new Error(`${file.name} is not a supported image.`);
        if (file.size > 20 * 1024 * 1024) throw new Error(`${file.name} is larger than 20 MB.`);
        archiveItems.push({ file, url: await imageDataUrl(file), targetId: cards[index].dataset.postId ?? "" });
      }
      renderMatches();
      syncArchive();
      if (review) review.hidden = false;
    } catch (error) {
      clearArchive();
      if (archiveFeedback) archiveFeedback.textContent = error instanceof Error ? error.message : "Could not review selected images.";
    }
  }
  batchInput?.addEventListener("change", async () => {
    const files = Array.from(batchInput.files ?? []);
    if (files.length) await reviewFiles(files);
  });
  archiveInput?.addEventListener("change", async () => {
    const archive = archiveInput.files?.[0];
    clearArchive();
    if (!archive) return;
    if (archiveFeedback) archiveFeedback.textContent = "Reading ZIP archive…";
    try {
      if (archive.size > 100 * 1024 * 1024) throw new Error("ZIP archive must be at most 100 MB.");
      const zip = await JSZip.loadAsync(archive);
      const entries = Object.values(zip.files).filter(entry => !entry.dir && !entry.name.split("/").some(part => part.startsWith(".") || part === "__MACOSX"));
      if (!entries.length) throw new Error("The ZIP archive contains no images.");
      if (entries.length > cards.length) throw new Error(`This Pool has only ${cards.length} original pages. The ZIP contains ${entries.length} files.`);
      const files: File[] = [];
      for (const entry of entries) {
        const extension = entry.name.split(".").pop()?.toLowerCase() ?? "";
        const type = types[extension];
        if (!type) throw new Error(`${entry.name} is not a supported image.`);
        const declaredSize = (entry as unknown as { _data?: { uncompressedSize?: number } })._data?.uncompressedSize;
        if (declaredSize === undefined || declaredSize > 20 * 1024 * 1024) throw new Error(`${entry.name} is larger than 20 MB or has no valid size.`);
        const blob = await entry.async("blob");
        if (blob.size > 20 * 1024 * 1024) throw new Error(`${entry.name} is larger than 20 MB.`);
        files.push(new File([blob], entry.name.split("/").pop() ?? entry.name, { type }));
      }
      await reviewFiles(files);
    } catch (error) {
      clearArchive();
      if (archiveFeedback) archiveFeedback.textContent = error instanceof Error ? error.message : "Could not read ZIP archive.";
    }
  });
  let uploading = false;
  async function uploadPages (pending: ArchiveMatch[], status: HTMLElement, fromReview: boolean): Promise<void> {
    if (uploading || !pending.length) return;
    const token = document.querySelector<HTMLMetaElement>("meta[name='csrf-token']")?.content;
    const form = find<HTMLFormElement>(".translation-upload-form");
    let endpoint = form?.action;
    if (!token || !endpoint || !form) {
      status.textContent = "Upload form is unavailable.";
      return;
    }
    let creating = form.dataset.createDraft === "true";
    if (creating && !find<HTMLSelectElement>("#pool_translation_language")?.value) {
      status.textContent = "Choose a translation language before saving pages.";
      return;
    }
    uploading = true;
    if (save) save.disabled = true;
    const submit = find<HTMLInputElement>("#translation-upload-submit");
    if (submit) submit.disabled = true;
    for (const [index, item] of pending.entries()) {
      status.textContent = `Saving page ${index + 1} of ${pending.length}…`;
      const body = new FormData();
      body.set("post_id", item.targetId);
      body.set("image", item.file);
      if (creating) {
        body.set("pool_translation[pool_id]", find<HTMLInputElement>("#pool_translation_pool_id")?.value ?? "");
        body.set("pool_translation[language]", find<HTMLSelectElement>("#pool_translation_language")?.value ?? "");
      }
      try {
        const response = await fetch(endpoint, { method: "POST", headers: { "X-CSRF-Token": token, "Accept": "application/json" }, body, credentials: "same-origin" });
        const result = await response.json() as { image_url?: string; details?: string; error?: string; add_page_url?: string; manage_url?: string };
        if (!response.ok || !result.image_url) throw new Error(result.error ?? "Upload failed.");
        if (creating) {
          if (!result.add_page_url || !result.manage_url) throw new Error("Draft was created, but its management link is missing.");
          form.action = result.add_page_url;
          form.dataset.createDraft = "false";
          form.dataset.manageUrl = result.manage_url;
          endpoint = result.add_page_url;
          creating = false;
        }
        const card = cardFor(item.targetId);
        if (card) {
          card.dataset.translationUrl = result.image_url;
          card.dataset.translationDetails = result.details ?? "";
          staged.delete(item.targetId);
          updateThumbnail(card);
        }
        if (fromReview) {
          archiveItems = archiveItems.filter(candidate => candidate !== item);
          renderMatches();
        }
        put("#translation-page-count", `${cards.filter(card => card.dataset.translationUrl).length} of ${cards.length} pages uploaded. Each original page can have one translated image.`);
      } catch (error) {
        const message = `${item.file.name}: ${error instanceof Error ? error.message : "Upload failed."} Saved pages remain in the draft.`;
        uploading = false;
        if (save) save.disabled = false;
        if (submit) submit.disabled = false;
        show(cardFor(item.targetId) ?? selected, false);
        status.textContent = message;
        if (form.dataset.manageUrl) {
          const link = document.createElement("a");
          link.href = form.dataset.manageUrl;
          link.textContent = "Open the draft";
          status.append(" ", link);
        }
        return;
      }
    }
    if (fromReview) clearArchive();
    if (archiveInput) archiveInput.value = "";
    if (batchInput) batchInput.value = "";
    uploading = false;
    if (save) save.disabled = false;
    if (submit) submit.disabled = false;
    show(selected, false);
    status.textContent = `All ${pending.length} selected pages saved.`;
    if (form.dataset.manageUrl) window.location.assign(form.dataset.manageUrl);
  }
  save?.addEventListener("click", async () => {
    if (!archiveItems.length || !archiveFeedback) return;
    if (new Set(archiveItems.map(item => item.targetId)).size !== archiveItems.length) {
      archiveFeedback.textContent = "Each image must match a different original page.";
      return;
    }
    await uploadPages([...archiveItems], archiveFeedback, true);
  });
  find<HTMLFormElement>(".translation-upload-form")?.addEventListener("submit", async event => {
    if (archiveItems.length) {
      event.preventDefault();
      if (feedback) feedback.textContent = "Review the matched images below, then choose Save matched pages.";
      review?.scrollIntoView({ block: "nearest" });
      return;
    }
    if (staged.size <= 1) return;
    event.preventDefault();
    if (!feedback) return;
    const pending = cards.flatMap(card => {
      const targetId = card.dataset.postId ?? "";
      const preview = staged.get(targetId);
      return preview ? [{ ...preview, targetId }] : [];
    });
    await uploadPages(pending, feedback, false);
  });
});

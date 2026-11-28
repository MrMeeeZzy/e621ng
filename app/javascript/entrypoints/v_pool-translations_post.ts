import State from "@/utility/StateUtils";

State.onReady(() => {
  if (document.getElementById("post-data")) {
    void Promise.all([
      import("@/pages/posts/show/toolbar/Voting"),
      import("@/pages/posts/show/toolbar/Favorites"),
      import("@/pages/posts/show/Recommended"),
      import("@/components/SubscribeTag"),
      import("@/pages/comments/comments"),
    ]).then(([voting, favorites, recommended, subscribe]) => {
      void voting.default.instance;
      void favorites.default.instance;
      void recommended.default.instance;
      void subscribe.default.instance;
    });
  }
  const image = document.querySelector<HTMLImageElement>(".translated-post #image");
  const size = document.querySelector<HTMLSelectElement>("#translation-image-resize-selector");
  if (!image || !size) return;
  const notice = document.querySelector<HTMLElement>(".translated-post #image-resize-notice");
  const percentage = document.querySelector<HTMLElement>(".translated-post #image-resize-size");
  const updateNotice = () => {
    if (!notice || !percentage || !image.naturalWidth) return;
    const ratio = image.getBoundingClientRect().width / image.naturalWidth;
    notice.hidden = ratio >= 0.995;
    percentage.textContent = `${Math.floor(ratio * 100)}%`;
  };
  image.addEventListener("load", updateNotice);
  window.addEventListener("resize", updateNotice);
  if (image.complete) updateNotice();
  size.addEventListener("change", () => {
    image.classList.remove("fit-window", "fit-window-vertical", "translation-sample");
    if (size.value === "fit") image.classList.add("fit-window");
    if (size.value === "fitv") image.classList.add("fit-window-vertical");
    if (size.value === "sample") image.classList.add("translation-sample");
    requestAnimationFrame(updateNotice);
  });
});

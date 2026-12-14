(function () {
  let reported = null;
  let scheduled = false;
  function report() {
    scheduled = false;
    const transparent = "rgba(0, 0, 0, 0)";
    let color = getComputedStyle(document.body).backgroundColor;
    if (color === transparent) {
      color = getComputedStyle(document.documentElement).backgroundColor;
    }
    if (color === transparent) {
      color = "rgb(255, 255, 255)";
    }
    if (color !== reported) {
      reported = color;
      window.webkit.messageHandlers.background.postMessage(color);
    }
  }
  function schedule() {
    if (!scheduled) {
      scheduled = true;
      requestAnimationFrame(report);
    }
  }
  report();
  window.addEventListener("load", schedule);
  const observer = new MutationObserver(schedule);
  observer.observe(document.documentElement, { attributes: true });
  observer.observe(document.body, { attributes: true });
  observer.observe(document.head, { attributes: true, childList: true, subtree: true });
  matchMedia("(prefers-color-scheme: dark)").addEventListener("change", schedule);
  for (const element of [document.documentElement, document.body]) {
    element.addEventListener("transitionend", schedule);
  }
})();
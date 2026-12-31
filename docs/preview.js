'use strict';

const preview = document.querySelector('.preview');
if (typeof preview.showModal === 'function') {
  const trigger = document.querySelector('.capture');
  const frame = preview.querySelector('.preview-frame');
  const zoom = preview.querySelector('.preview-zoom');
  const zoomLabel = zoom.textContent;
  const image = trigger.querySelector('img').cloneNode();
  frame.append(image);

  function toggleZoom(event) {
    // Keep the tapped detail in view. The toolbar zooms around the center.
    const rect = image.getBoundingClientRect();
    const x = event.target === image ? (event.clientX - rect.left) / rect.width : 0.5;
    const y = event.target === image ? (event.clientY - rect.top) / rect.height : 0.5;
    const expanded = frame.classList.toggle('expanded');
    zoom.textContent = expanded ? zoom.dataset.fit : zoomLabel;
    if (expanded) {
      frame.scrollLeft = x * image.clientWidth - frame.clientWidth / 2;
      frame.scrollTop = y * image.clientHeight - frame.clientHeight / 2;
    }
  }

  trigger.disabled = false;
  trigger.addEventListener('click', () => {
    frame.classList.remove('expanded');
    zoom.textContent = zoomLabel;
    preview.showModal();
  });
  zoom.addEventListener('click', toggleZoom);
  image.addEventListener('click', toggleZoom);
  preview.addEventListener('click', event => {
    if (event.target === preview || event.target === frame || event.target.closest('.preview-close')) {
      preview.close();
    }
  });
}

// Keep the same official badge available if the Microsoft image host is blocked.
const badge = document.querySelector('.store img[data-fallback]');
if (badge) {
  const useLocalBadge = () => {
    if (badge.dataset.fallback) {
      badge.src = badge.dataset.fallback;
      delete badge.dataset.fallback;
    }
  };
  badge.addEventListener('error', useLocalBadge, {once: true});
  if (badge.complete && !badge.naturalWidth) useLocalBadge();
}

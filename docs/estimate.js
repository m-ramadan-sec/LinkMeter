'use strict';

const size = document.getElementById('size');
const speed = document.getElementById('speed');
const result = document.querySelector('output');
const arabic = document.documentElement.lang === 'ar';
const units = arabic ? ['يوم', 'س', 'د', 'ث'] : ['d', 'h', 'min', 's'];

function estimate() {
  if (![size, speed].every(input => input.validity.valid && input.valueAsNumber > 0)) {
    result.textContent = arabic ? 'أدخل حجمًا وسرعة موجبين ضمن النطاق' : 'Use positive values within range';
    return;
  }
  let seconds = Math.ceil(size.valueAsNumber * 8000 / speed.valueAsNumber);
  const parts = [86400, 3600, 60, 1].map((factor, i) => {
    const value = Math.floor(seconds / factor);
    seconds %= factor;
    return value ? value.toLocaleString(arabic ? 'ar-EG' : 'en') + ' ' + units[i] : '';
  });
  result.textContent = parts.filter(Boolean).join('  ');
}
size.addEventListener('input', estimate);
speed.addEventListener('input', estimate);
estimate();

const capture = document.querySelector('.capture');
const switches = document.querySelectorAll('[data-screen]');
for (const button of switches) {
  button.addEventListener('click', () => {
    for (const option of switches) option.setAttribute('aria-pressed', String(option === button));
    capture.href = button.dataset.screen;
    capture.querySelector('img').src = button.dataset.screen;
  });
}

function showGuide() {
  if (location.hash === '#install') document.getElementById('install').open = true;
  if (location.hash === '#ar' && !arabic) location.replace('ar.html');
}
window.addEventListener('hashchange', showGuide);
showGuide();

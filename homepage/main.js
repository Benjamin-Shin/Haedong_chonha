// 시대 고르기: 띠를 누르면 그 시대로 옮기고, 옆으로 넘기면 띠의 표시가 따라간다.
{
  const reel = document.querySelector('.reel');
  const bar = document.querySelector('.tl');
  const tabs = [...bar.children];
  const slow = matchMedia('(prefers-reduced-motion:reduce)').matches ? 'auto' : 'smooth';
  let now = -1;
  const mark = () => {
    const i = Math.round(reel.scrollLeft / reel.clientWidth);
    if (i === now) return;
    now = i;
    tabs.forEach((t, k) => k === i ? t.setAttribute('aria-current', 'true') : t.removeAttribute('aria-current'));
    const t = tabs[i];
    bar.scrollTo({left: t.offsetLeft - (bar.clientWidth - t.offsetWidth) / 2, behavior: slow});
  };
  const go = i => reel.scrollTo({left: Math.max(0, Math.min(tabs.length - 1, i)) * reel.clientWidth, behavior: slow});
  tabs.forEach((t, i) => t.addEventListener('click', e => { e.preventDefault(); go(i); }));
  reel.addEventListener('scroll', mark, {passive: true});
  reel.addEventListener('keydown', e => {
    const d = {ArrowLeft: -1, ArrowRight: 1}[e.key];
    if (d) { e.preventDefault(); go(now + d); }
  });
  mark();
}

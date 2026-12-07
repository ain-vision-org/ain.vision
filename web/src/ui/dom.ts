// أدوات صغيرة لبناء الشاشات. كل زرار ليه نص ظاهر بيقراه قارئ الشاشة (Semantics).
export function el<K extends keyof HTMLElementTagNameMap>(
  tag: K,
  props: Partial<HTMLElementTagNameMap[K]> & { className?: string; label?: string } = {},
  ...children: (Node | string)[]
): HTMLElementTagNameMap[K] {
  const e = document.createElement(tag);
  const { label, ...rest } = props;
  Object.assign(e, rest);
  if (label) e.setAttribute('aria-label', label);
  for (const c of children) e.append(c);
  return e;
}

export function button(text: string, onClick: () => void, className = ''): HTMLButtonElement {
  const b = el('button', { type: 'button', className, textContent: text });
  b.addEventListener('click', onClick);
  return b;
}

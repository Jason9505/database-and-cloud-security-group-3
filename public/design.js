// Page layout, set from JavaScript. The site has no CSS file.
const line = '1px solid #ccc';
const columns = 'repeat(auto-fit, minmax(min(100%, 280px), 1fr))';

const look = {
  body: { maxWidth: '1100px', margin: '0 auto', padding: '0 16px', background: '#fff', color: '#111', font: '15px/1.5 Arial, sans-serif' },
  h1: { fontSize: '24px', margin: '0' },
  h2: { fontSize: '19px', margin: '0' },
  a: { color: '#111' },
  hr: { border: '0', borderTop: line, margin: '0' },
  'button, input, select, textarea': { font: '15px/1.4 Arial, sans-serif', boxSizing: 'border-box' },
  button: { padding: '6px 14px' },
  '.button': { padding: '6px 14px', background: '#efefef', border: '1px solid #767676', borderRadius: '3px', textDecoration: 'none' },
  'label input, label select, label textarea': { display: 'block', width: '100%', marginTop: '4px', padding: '7px 8px' },
  label: { display: 'block', fontSize: '14px', fontWeight: 'bold' },

  '.bar': { display: 'flex', flexWrap: 'wrap', alignItems: 'center', justifyContent: 'space-between', gap: '8px 16px', margin: '12px 0' },
  '.brand': { fontSize: '18px' },
  nav: { display: 'flex', flexWrap: 'wrap', gap: '6px 20px', margin: '0 0 12px' },
  'nav a': { textDecoration: 'none' },
  'nav a[aria-current]': { fontWeight: 'bold', textDecoration: 'underline' },
  main: { padding: '20px 0' },
  '#message': { margin: '0 0 16px', padding: '9px 12px', border: '1px solid #888', background: '#f5f5f5' },
  '#mode': { fontSize: '13px', color: '#555' },

  '.title': { display: 'flex', flexWrap: 'wrap', alignItems: 'center', justifyContent: 'space-between', gap: '10px', margin: '8px 0 16px' },
  '.tools': { display: 'flex', flexWrap: 'wrap', alignItems: 'center', gap: '8px', margin: '0 0 14px' },
  '.tools input': { flex: '0 1 320px', minWidth: '140px', padding: '7px 8px' },
  '.tools span': { marginLeft: 'auto', color: '#555' },
  '.table': { overflowX: 'auto' },
  table: { width: '100%', borderCollapse: 'collapse', whiteSpace: 'nowrap' },
  'th, td': { border: line, padding: '8px 12px', textAlign: 'left' },
  th: { background: '#eee' },
  'td button': { padding: '3px 10px' },

  '.panel': { border: line, padding: '18px', margin: '0 0 16px' },
  '.panel p': { margin: '0 0 14px' },
  '.fields': { display: 'grid', gridTemplateColumns: columns, gap: '16px' },
  '.fields p': { margin: '0' },
  '.wide': { gridColumn: '1 / -1' },
  '.narrow': { maxWidth: '440px' },
  dt: { fontSize: '14px', color: '#555' },
  dd: { margin: '0', fontWeight: 'bold', overflowWrap: 'anywhere' },

  '.login': { maxWidth: '400px', margin: '32px auto 0' },
  '.login h1': { margin: '0 0 18px' },
  '#preview': { borderTop: line, marginTop: '20px', fontSize: '14px' },
  '#preview button': { padding: '4px 10px', fontSize: '14px' },
  '.note': { fontSize: '13px', color: '#555' },
  dialog: { maxWidth: '420px', border: '1px solid #888', padding: '20px' }
};

function apply(root) {
  for (const [selector, rules] of Object.entries(look)) {
    if (root.matches(selector)) Object.assign(root.style, rules);
    for (const element of root.querySelectorAll(selector)) Object.assign(element.style, rules);
  }
}

apply(document.body);
new MutationObserver(changes => {
  for (const { addedNodes } of changes) {
    for (const node of addedNodes) if (node.nodeType === Node.ELEMENT_NODE) apply(node);
  }
}).observe(document.body, { childList: true, subtree: true });

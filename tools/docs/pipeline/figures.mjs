// The sentence before every figure: "Figure N shows the <caption>", and for a diagram a link to its source on Drive
// (data/drive-ids.json: "<NN_Folder>/<file>" → Drive file ID). Pictures are always inserted upright.
const esc = (s) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
const lower = (s) => (/^[A-Z][a-z]/.test(s) ? s[0].toLowerCase() + s.slice(1) : s);
const slash = (p) => p.replaceAll('\\', '/');

/** Drive key of a figure's source: its .drawio beside the PNG, else the PNG itself; null outside docs/Diagrams. */
export function driveKey(file, diagrams, ids) {
  const rel = slash(file).slice(slash(diagrams).length + 1);
  if (!slash(file).startsWith(slash(diagrams) + '/')) return null;
  const drawio = rel.replace(/\.png$/, '.drawio');
  return drawio in ids || !(rel in ids) ? drawio : rel;
}

export function figureSentence(n, caption, file, { diagrams, ids, custom }) {
  const body = custom ?? `the ${lower(caption).replace(/^the /i, '')}`;
  const key = driveKey(file, diagrams, ids);
  if (!key) return `Figure ${n} shows ${esc(body)}.`;
  if (!ids[key]) throw new Error(`no Drive ID for ${key} (tools/docs/data/drive-ids.json)`);
  const url = `https://drive.google.com/file/d/${ids[key]}/view?usp=drive_link`;
  return `Figure ${n} shows ${esc(body)} (<a href="${url}">${esc(key.split('/').pop())}</a>).`;
}

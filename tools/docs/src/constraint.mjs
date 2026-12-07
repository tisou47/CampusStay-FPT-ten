// A PostgreSQL constraint definition (pg_get_constraintdef) as a reader writes it: no casts, IN lists, no extra
// parentheses. The meaning is unchanged.
const CAST = /::(?:character varying|text|bpchar|numeric|regclass|jsonb)(?:\[\])?/g

/** Removes "(" … ")" pairs around a whole expression, e.g. "((a > 0))" → "a > 0". */
function unwrap(s) {
  for (;;) {
    if (!s.startsWith('(') || !s.endsWith(')')) return s
    let depth = 0
    for (let i = 0; i < s.length; i++) {
      if (s[i] === '(') depth++
      else if (s[i] === ')' && --depth === 0 && i < s.length - 1) return s
    }
    s = s.slice(1, -1)
  }
}

export function readableConstraint(def) {
  let s = def.replace(CAST, '')
  s = s.replace(/\(?(\w+)\)? = ANY \(\(?ARRAY\[([^\]]*)\]\)?\)/g, '$1 IN ($2)')
  s = s.replace(/\(?(\w+)\)? <> ALL \(\(?ARRAY\[([^\]]*)\]\)?\)/g, '$1 NOT IN ($2)')
  if (!/^(CHECK|EXCLUDE) /.test(s)) return s
  // A bare column in parentheses, e.g. "(status) = 'A'"; a function call keeps its own.
  s = s.replace(/(?<![\w])\((\w+)\)/g, '$1')
  let prev
  do { prev = s; s = s.replace(/\(\(([^()]*)\)\)/g, '($1)') } while (s !== prev)
  const check = s.match(/^CHECK \((.*)\)$/)
  return check ? `CHECK (${unwrap(check[1])})` : s
}

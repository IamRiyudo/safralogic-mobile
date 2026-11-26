#!/usr/bin/env python3
"""Confere 1:1 os tokens de cor do web (src/index.css) com o app_colors.dart.

Uso: python3 tool/check_web_colors.py [index.css] [app_colors.dart] [saida.md]
Sai com código 1 se algum par divergir.
"""
import re, sys

CSS = sys.argv[1] if len(sys.argv) > 1 else '/Users/carlosgarcia/projetos/safralogic-frontend-saida/src/index.css'
DART = sys.argv[2] if len(sys.argv) > 2 else 'lib/core/theme/app_colors.dart'
OUT = sys.argv[3] if len(sys.argv) > 3 else None

# token do web -> constante Dart
PAIRS = [
    ('background', 'fundo'), ('foreground', 'texto'), ('card', 'cartao'),
    ('muted', 'apoio'), ('muted-foreground', 'textoSecundario'),
    ('border', 'divisoria'), ('input', 'bordaDeCampo'), ('ring', 'marca'),
    ('primary', 'marca'), ('primary-hover', 'marcaEscura'),
    ('primary-subtle', 'marcaClara'), ('primary-light', 'marcaSobreEscuro'),
    ('success', 'sucesso'), ('success-strong', 'sucessoForte'), ('success-subtle', 'sucessoClaro'),
    ('warning', 'alerta'), ('warning-strong', 'alertaForte'), ('warning-subtle', 'alertaClaro'),
    ('destructive', 'erro'), ('destructive-strong', 'erroForte'), ('destructive-subtle', 'erroClaro'),
    ('sidebar', 'moldura'), ('sidebar-muted', 'molduraTextoSecundario'),
    ('sidebar-active', 'marcaSobreEscuro'), ('sidebar-border', 'molduraBorda'),
    ('sidebar-hover', 'molduraHover'), ('sidebar-selecionado', 'molduraSelecionado'),
    ('visor', 'visor'), ('visor-muted', 'visorTextoSecundario'),
    ('visor-accent', 'visorDestaque'), ('visor-warning', 'visorAlerta'),
    ('fita', 'fita'), ('fita-borda', 'fitaBorda'),
    ('op-plantio', 'opPlanting'), ('op-colheita', 'opHarvesting'),
    ('op-pulverizacao', 'opSpraying'), ('op-adubacao', 'opFertilizing'),
    ('op-calagem', 'opLiming'), ('op-outro', 'opOther'),
]

css = open(CSS).read()
root = css[css.index(':root {'):css.index('@theme inline')]
web = {m.group(1): m.group(2).lower() for m in re.finditer(r'^\s*--([a-z-]+):\s*(#[0-9a-fA-F]{6})\b', root, re.M)}
dart = {m.group(1): m.group(2).lower() for m in re.finditer(r'static const (\w+) = Color\(0x([0-9A-Fa-f]{8})\)', open(DART).read())}
# veu-modal = sidebar a 55%
VEU = ('veu-modal', 'scrim', web['sidebar'])

rows, bad = [], 0
for token, const in PAIRS:
    w = web.get(token)
    d = dart.get(const)
    d_hex = '#' + d[2:] if d else None
    ok = w is not None and d_hex == w
    bad += not ok
    rows.append((token, const, w, d_hex, 'igual' if ok else 'DIFERENTE'))
# veu-modal: cor + alfa 55% (0x8C)
d = dart.get('scrim')
ok = d is not None and d[2:] == VEU[2][1:] and d[:2] == '8c'
bad += not ok
rows.append(('veu-modal (sidebar 55%)', 'scrim', VEU[2] + ' @55%', '#' + d[2:] + ' @' + str(round(int(d[:2], 16) / 255 * 100)) + '%' if d else None, 'igual' if ok else 'DIFERENTE'))

lines = ['| token do web | constante Dart | web | app | conferência |', '|---|---|---|---|---|']
lines += [f'| `--{t}` | `AppColors.{c}` | {w} | {d} | {r} |' for t, c, w, d, r in rows]
text = '\n'.join(lines)
print(text)
print(f'\n{len(rows) - bad}/{len(rows)} iguais')
if OUT:
    open(OUT, 'w').write(text + f'\n\n{len(rows) - bad}/{len(rows)} iguais\n')
sys.exit(1 if bad else 0)

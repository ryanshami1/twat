"""Puts a website someone made with MacIV on this site, or takes it off again.

    add.py zip <file> <issue number>    checks the zip file and adds it
    add.py issue                        the same for the file linked in $BODY, for issue $NUMBER
    add.py remove <issue number>
    add.py                              only writes list.js again

Nothing that is sent in is ever used as code: known words, numbers and pictures are copied into new files and the rest is left out.
"""
import io, json, os, pathlib, re, shutil, struct, sys, urllib.request, zipfile, zlib

HERE = pathlib.Path(__file__).resolve().parent
KINDS = {'heading', 'text', 'picture', 'beside', 'link', 'line', 'gap'}
SIZES = {12, 13, 14, 16, 18, 26, 30}
MOST = 10_000_000


class Wrong(Exception):
    pass


def need(ok, why):
    if not ok:
        raise Wrong(why)


def words(v, most):
    need(isinstance(v, str) and len(v) <= most, 'some words in it are too long')
    return ''.join(c for c in v if c == '\n' or c.isprintable())


def number(v, most):
    need(type(v) is int and 0 <= v <= most, 'a number in it is out of range')
    return v


def png(d):
    """The same picture without anything hidden in it."""
    need(d[:8] == b'\x89PNG\r\n\x1a\n', 'a picture in it is not a PNG')
    out, at, seen = [d[:8]], 8, []
    while at + 12 <= len(d):
        n, kind = struct.unpack('>I4s', d[at:at + 8])
        body = d[at + 8:at + 8 + n]
        need(at + 12 + n <= len(d) and struct.unpack('>I', d[at + 8 + n:at + 12 + n])[0] == zlib.crc32(kind + body), 'a picture in it is damaged')
        if kind == b'IHDR':
            w, h = struct.unpack('>II', body[:8])
            need(0 < w <= 616 and 0 < h <= 616, 'a picture in it is too big')
        if kind in (b'IHDR', b'PLTE', b'tRNS', b'IDAT', b'IEND'):
            out.append(d[at:at + 12 + n])
            seen.append(kind)
        at += 12 + n
        if kind == b'IEND':
            break
    need(seen and seen[0] == b'IHDR' and seen[-1] == b'IEND' and b'IDAT' in seen, 'a picture in it is damaged')
    return b''.join(out)


def read(data, issue):
    need(len(data) <= MOST, 'the file is too big')
    try:
        z = zipfile.ZipFile(io.BytesIO(data))
        files = {i.filename: i for i in z.infolist()}
        need(len(files) <= 200 and sum(i.file_size for i in files.values()) <= 4 * MOST, 'the file is too big')
        need('site.json' in files and files['site.json'].file_size <= 1_000_000, 'there is no website in the file')
        s = json.loads(z.read('site.json'))
    except (zipfile.BadZipFile, ValueError, RuntimeError, NotImplementedError, RecursionError):
        raise Wrong('the file could not be read')
    need(isinstance(s, dict), 'there is no website in the file')
    a = s.get('address')
    need(isinstance(a, str) and len(a) <= 40 and re.fullmatch(r'www\.[a-z0-9]([a-z0-9-]*[a-z0-9])?\.[a-z0-9]+|[a-z0-9]([a-z0-9-]*[a-z0-9])?\.websitebuilder\.com', a) and a != 'www.websitebuilder.com', 'its address can not be used')
    need(f'"{a}~' not in (HERE.parent / 'site/list.js').read_text(), 'the game already has a website at that address')
    old = HERE / a / 'site.json'
    need(not old.exists() or json.loads(old.read_text()).get('issue') == issue, 'someone else already has that address')
    pages, names, pictures = s.get('pages'), [], {}
    need(isinstance(pages, list) and 0 < len(pages) <= 20, 'it has no pages, or too many')
    out = {'address': a, 'author': words(s.get('author', ''), 60), 'issue': issue, 'pages': []}
    for p in pages:
        need(isinstance(p, dict) and isinstance(p.get('name'), str) and re.fullmatch(r'[a-z0-9]{1,20}', p['name']) and p['name'] not in names, 'a page has a name that can not be used')
        names.append(p['name'])
        blocks = p.get('blocks')
        need(isinstance(blocks, list) and len(blocks) <= 200, 'there is too much on a page')
        q = {'name': p['name'], 'title': words(p.get('title', ''), 200), 'blocks': []}
        for k in ('back', 'ink', 'links'):
            q[k] = number(p.get(k, 0), 0xFFFFFF)
        for b in blocks:
            need(isinstance(b, dict) and isinstance(b.get('kind'), str) and b['kind'] in KINDS, 'something on a page is not known here')
            c = {'kind': b['kind'], 'text': words(b.get('text', ''), 10_000), 'link': words(b.get('link', ''), 100), 'align': number(b.get('align', 0), 2), 'size': b.get('size', 14)}
            need(type(c['size']) is int and c['size'] in SIZES, 'a letter size is not known here')
            for k in ('ink', 'back'):
                if b.get(k) is not None:
                    c[k] = number(b[k], 0xFFFFFF)
            n = b.get('picture', '')
            if n and c['kind'] in ('picture', 'beside'):
                need(isinstance(n, str) and re.fullmatch(r'[a-z0-9]{1,20}', n) and n + '.png' in files, 'a picture is missing')
                pictures[n] = pictures.get(n) or png(z.read(n + '.png'))
                w, h = struct.unpack('>II', pictures[n][16:24])
                c.update(picture=n, wide=w, high=h)
            q['blocks'].append(c)
        out['pages'].append(q)
    need(names[0] == 'index', 'it has no first page')
    return out, pictures


def add(data, issue):
    s, pictures = read(data, issue)
    remove(issue)
    d = HERE / s['address']
    d.mkdir()
    (d / 'site.json').write_text(json.dumps(s, indent=1, sort_keys=True) + '\n')
    for n, p in pictures.items():
        (d / (n + '.png')).write_bytes(p)
    return s['address']


def remove(issue):
    gone = []
    for f in HERE.glob('*/site.json'):
        if json.loads(f.read_text()).get('issue') == issue:
            gone.append(f.parent.name)
            shutil.rmtree(f.parent)
    return gone


def write():
    all_ = {f.parent.name: json.loads(f.read_text()) for f in sorted(HERE.glob('*/site.json'))}
    (HERE / 'list.js').write_text('const people = ' + json.dumps(all_, sort_keys=True) + '\n')


def fetch(body):
    u = re.findall(r'https://github\.com/user-attachments/files/\d+/[\w.-]+\.zip', body)
    need(u, 'there is no zip file in the message')
    with urllib.request.urlopen(u[-1], timeout=60) as r:
        return r.read(MOST + 1)


if __name__ == '__main__':
    a = sys.argv[1:] + ['']
    try:
        if a[0] == 'zip':
            print(add(pathlib.Path(a[1]).read_bytes(), int(a[2])), 'is on the tw@ website now.')
        elif a[0] == 'issue':
            print(add(fetch(os.environ['BODY']), int(os.environ['NUMBER'])), 'is on the tw@ website now. It can take a few minutes to show up.')
        elif a[0] == 'remove':
            print(', '.join(remove(int(a[1]))) or 'Nothing', 'was taken off the tw@ website.')
    except Wrong as e:
        print(f'This website could not be added: {e}.')
        sys.exit(2)
    write()

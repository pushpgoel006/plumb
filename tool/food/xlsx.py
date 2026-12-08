"""Minimal .xlsx reader (stdlib only): yields rows of the first sheet as lists of strings."""
import re, sys, zipfile, xml.etree.ElementTree as ET
NS = {'m': 'http://schemas.openxmlformats.org/spreadsheetml/2006/main'}

def col_index(ref):
    letters = re.match(r'[A-Z]+', ref).group(0)
    n = 0
    for ch in letters:
        n = n * 26 + (ord(ch) - 64)
    return n - 1

def rows(path, sheet=1):
    z = zipfile.ZipFile(path)
    shared = []
    if 'xl/sharedStrings.xml' in z.namelist():
        for si in ET.fromstring(z.read('xl/sharedStrings.xml')).findall('m:si', NS):
            shared.append(''.join(t.text or '' for t in si.iter('{%s}t' % NS['m'])))
    sheet_xml = ET.fromstring(z.read(f'xl/worksheets/sheet{sheet}.xml'))
    for r in sheet_xml.find('m:sheetData', NS).findall('m:row', NS):
        out = []
        for c in r.findall('m:c', NS):
            i = col_index(c.get('r'))
            while len(out) < i:
                out.append('')
            v = c.find('m:v', NS)
            t = c.get('t')
            if t == 's' and v is not None:
                out.append(shared[int(v.text)])
            elif t == 'inlineStr':
                out.append(''.join(x.text or '' for x in c.iter('{%s}t' % NS['m'])))
            else:
                out.append(v.text if v is not None else '')
        yield out

if __name__ == '__main__':
    it = rows(sys.argv[1])
    header = next(it)
    print(len(header), 'columns')
    print(header[:40])
    for i, r in enumerate(it):
        if i < 4:
            print(r[:16])
    print('rows', i + 1)

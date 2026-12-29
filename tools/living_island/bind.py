"""Вставляет уже выданные Roblox ID. Сеть и исходные рабочие папки не нужны."""
from pathlib import Path
import json
import sys
import xml.etree.ElementTree as ET

def bind(folder, ids, dest):
    manifest=json.loads((folder/'upload.json').read_text('utf8'))
    tree=ET.parse(folder/'FangsAlive.rbxmx')
    parts={i.findtext('Properties/string[@name="Name"]'):i for i in tree.iter('Item') if i.get('class')=='MeshPart'}
    for item in manifest:
        key=item['key']
        if not str(ids.get(key,'')).isdigit() or int(ids[key])<=0:
            raise ValueError('Нет числового ID для '+key)
        if (folder/item['file']).stat().st_size!=item['size']:
            raise ValueError('Изменился размер '+key)
    for item in manifest:
        if 'part' not in item:continue
        part=parts[item['part']]
        for field,key in [('MeshContent',item['key']),('TextureContent',item['texture'])]:
            node=part.find('Properties/Content[@name="'+field+'"]/uri')
            if node.text!='rbxassetid://0':raise ValueError('Уже назначен '+key)
            node.text='rbxassetid://'+str(ids[key])
    if any(n.text=='rbxassetid://0' for n in tree.iter('uri')):
        raise ValueError('Остались пустые ссылки')
    tree.write(dest,encoding='utf-8')
    print(dest)

if __name__=='__main__':
    folder=Path('assets_out/island')
    bind(folder,json.loads(Path(sys.argv[1]).read_text('utf-8-sig')),folder/'FangsAlive_ready.rbxmx')

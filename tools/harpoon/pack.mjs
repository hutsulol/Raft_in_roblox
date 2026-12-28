// node tools/harpoon/pack.mjs <Ostroga.glb> (Node 24). Цвет грани берём в центре треугольника.
import { readFileSync, writeFileSync } from 'node:fs'
import { inflateSync, zstdCompressSync, constants } from 'node:zlib'
import assert from 'node:assert/strict'

const file = readFileSync(process.argv[2])
const end = 20 + file.readUInt32LE(12)
const gltf = JSON.parse(file.toString('utf8', 20, end))
function view(index) {
  const { byteOffset = 0, byteLength } = gltf.bufferViews[index]
  return file.subarray(end + 8 + byteOffset, end + 8 + byteOffset + byteLength)
}
function accessor(index, Type) {
  const a = gltf.accessors[index], b = view(a.bufferView)
  assert(!a.byteOffset && !gltf.bufferViews[a.bufferView].byteStride)
  return new Type(b.buffer, b.byteOffset, b.length / Type.BYTES_PER_ELEMENT)
}
const [body] = gltf.nodes.filter(n => n.mesh === 0)
assert(!body.rotation && !body.scale && !body.translation && gltf.meshes[0].primitives.length === 1)
const prim = gltf.meshes[0].primitives[0], attr = prim.attributes
const xyz = accessor(attr.POSITION, Float32Array), normal = accessor(attr.NORMAL, Float32Array)
const uv = accessor(attr.TEXCOORD_0, Float32Array), faces = accessor(prim.indices, Uint16Array)

// Встроенная текстура Ostroga — RGB8 без чересстрочной развёртки.
const png = view(gltf.images[0].bufferView)
const width = png.readUInt32BE(16), height = png.readUInt32BE(20), stride = width * 3 + 1
assert.deepEqual([...png.subarray(24, 29)], [8, 2, 0, 0, 0])
const chunks = []
for (let i = 8; i < png.length;) {
  const size = png.readUInt32BE(i)
  if (png.toString('ascii', i+4, i+8) === 'IDAT') chunks.push(png.subarray(i+8, i+8+size))
  i += size + 12
}
const rgb = inflateSync(Buffer.concat(chunks))
for (let row = 0; row < rgb.length; row += stride) {
  const mode = rgb[row]
  for (let i = row+1; i < row+stride; i++) {
    const a = i > row+3 ? rgb[i-3] : 0, b = row ? rgb[i-stride] : 0, c = row && i > row+3 ? rgb[i-stride-3] : 0
    const x = Math.abs(b-c), y = Math.abs(a-c), z = Math.abs(a+b-2*c)
    const paeth = x <= y && x <= z ? a : y <= z ? b : c
    rgb[i] += mode === 4 ? paeth : mode === 3 ? (a+b)>>1 : mode === 2 ? b : mode === 1 ? a : 0
  }
}
const samples = []
for (let i = 0; i < faces.length; i += 3) {
  const mean = k => (uv[2*faces[i]+k]+uv[2*faces[i+1]+k]+uv[2*faces[i+2]+k])/3
  const p = 1 + Math.floor(mean(1)*height)*stride + Math.floor(mean(0)*width)*3
  samples.push([...rgb.subarray(p,p+3)])
}
const palette = []
function split(colors, depth) {
  if (!depth) {
    const hex = [0,1,2].map(k => Math.round(colors.reduce((s,c) => s+c[k],0)/colors.length).toString(16).padStart(2,'0')).join('')
    for (const c of colors) c.index = palette.length
    palette.push(hex)
    return
  }
  const spans = [0,1,2].map(k => {
    const channel = colors.map(c => c[k])
    return Math.max(...channel)-Math.min(...channel)
  })
  const k = spans.indexOf(Math.max(...spans))
  colors.sort((a,b) => a[k]-b[k])
  split(colors.slice(0,colors.length/2),depth-1)
  split(colors.slice(colors.length/2),depth-1)
}
split(samples.slice(),8)

// Индексы GLB уже разделяют вершины на острых рёбрах.
const nv = xyz.length/3, nf = faces.length/3, scale = 8000
const data = Buffer.alloc(4 + 9*nv + 7*nf)
data.writeUInt16LE(nv)
data.writeUInt16LE(nf,2)
for (let i = 0; i < xyz.length; i++) {
  data.writeInt16LE(Math.round(xyz[i]*scale),4+2*i)
  data.writeInt8(Math.round(normal[i]*127),4+6*nv+i)
}
for (let i = 0; i < faces.length; i++) data.writeUInt16LE(faces[i],4+9*nv+2*i)
samples.forEach((s,i) => data[4+9*nv+6*nf+i] = s.index)
const packed = zstdCompressSync(data,{params:{[constants.ZSTD_c_compressionLevel]:17}}).toString('base64')
writeFileSync('src/ReplicatedStorage/HarpoonMesh.lua', [
  '-- Ostroga.glb • tools/harpoon/pack.mjs • ' + nf + ' треугольника',
  'return {', '\tscale = '+scale+',', '\tpalette = { '+palette.map(c => '"'+c+'"').join(', ')+' },',
  '\tdata = "'+packed+'",', '}', ''
].join('\n'))
console.log(nv, nf, packed.length)

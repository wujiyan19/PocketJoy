/* Combine light/dark toy GLBs into one shared-geometry GLB with lossless Uint16 vertex indexing. */
const fs = require('node:fs');
const path = require('node:path');
const { encodeToyGlb } = require('./encode-toy-glb.cjs');

const toyDir = path.resolve(__dirname, '../entry/src/main/resources/rawfile/toy');

function readGlb(filePath) {
  const data = fs.readFileSync(filePath);
  const jsonLen = data.readUInt32LE(12);
  const json = JSON.parse(data.subarray(20, 20 + jsonLen).toString('utf8'));
  const binLen = data.readUInt32LE(20 + jsonLen);
  const bin = data.subarray(28 + jsonLen, 28 + jsonLen + binLen);
  return { json, bin };
}

function viewBytes(glb, accessorIdx) {
  const acc = glb.json.accessors[accessorIdx];
  const view = glb.json.bufferViews[acc.bufferView];
  const start = (view.byteOffset || 0) + (acc.byteOffset || 0);
  return glb.bin.subarray(start, start + view.byteLength);
}

function stripDefaultTrs(node) {
  if (node.name === 'part') delete node.name;
  if (Array.isArray(node.translation) && node.translation[0] === 0 && node.translation[1] === 0 && node.translation[2] === 0) {
    delete node.translation;
  }
  if (Array.isArray(node.rotation) && node.rotation[0] === 0 && node.rotation[1] === 0 && node.rotation[2] === 0 && node.rotation[3] === 1) {
    delete node.rotation;
  }
  if (Array.isArray(node.scale) && node.scale[0] === 1 && node.scale[1] === 1 && node.scale[2] === 1) {
    delete node.scale;
  }
}

function cloneSubtree(nodes, nodeIdx, darkMeshMap, suffix) {
  const src = nodes[nodeIdx];
  const copy = JSON.parse(JSON.stringify(src));
  if (copy.mesh !== undefined && darkMeshMap.has(copy.mesh)) {
    copy.mesh = darkMeshMap.get(copy.mesh);
  }
  if (suffix && copy.name) copy.name = copy.name + suffix;
  stripDefaultTrs(copy);
  const newIdx = nodes.length;
  nodes.push(copy);
  if (Array.isArray(copy.children)) {
    copy.children = copy.children.map(child => cloneSubtree(nodes, child, darkMeshMap, ''));
  }
  return newIdx;
}

function subtreeHasDifferingMesh(nodes, nodeIdx, diffSet) {
  const n = nodes[nodeIdx];
  if (n.mesh !== undefined && diffSet.has(n.mesh)) return true;
  if (Array.isArray(n.children)) {
    return n.children.some(c => subtreeHasDifferingMesh(nodes, c, diffSet));
  }
  return false;
}

function optimizePair(baseName) {
  const lightPath = path.join(toyDir, `${baseName}.glb`);
  const darkPath = path.join(toyDir, `${baseName}_dark.glb`);
  const lightSize = fs.statSync(lightPath).size;
  const darkSize = fs.statSync(darkPath).size;
  const light = readGlb(lightPath);
  const dark = readGlb(darkPath);

  if (JSON.stringify(light.json) !== JSON.stringify(dark.json)) {
    throw new Error(`${baseName}: light and dark JSON chunks differ`);
  }

  const diffMeshes = new Set();
  for (let m = 0; m < light.json.meshes.length; m++) {
    const lp = light.json.meshes[m].primitives[0];
    const dp = dark.json.meshes[m].primitives[0];
    const lc = viewBytes(light, lp.attributes.COLOR_0);
    const dc = viewBytes(dark, dp.attributes.COLOR_0);
    if (!lc.equals(dc)) diffMeshes.add(m);
  }

  // Rebuild bufferViews, accessors, and meshes cleanly with lossless Uint16 indexing.
  const bufferViews = [];
  const accessors = [];
  const chunks = [];
  const meshes = [];
  const darkMeshMap = new Map();

  function pad4(buf) {
    const rem = buf.length % 4;
    if (rem === 0) return buf;
    return Buffer.concat([buf, Buffer.alloc(4 - rem)]);
  }

  function addAccessor(buf, componentType, count, type, target, min, max) {
    const padded = pad4(buf);
    const bvIdx = bufferViews.length;
    bufferViews.push({ buffer: 0, byteOffset: 0, byteLength: buf.length, target });
    chunks.push(padded);
    const acc = { bufferView: bvIdx, componentType, count, type };
    if (min !== undefined) acc.min = min;
    if (max !== undefined) acc.max = max;
    const accIdx = accessors.length;
    accessors.push(acc);
    return accIdx;
  }

  for (let m = 0; m < light.json.meshes.length; m++) {
    const lp = light.json.meshes[m].primitives[0];
    const dp = dark.json.meshes[m].primitives[0];
    const isDiff = diffMeshes.has(m);

    const posAcc = light.json.accessors[lp.attributes.POSITION];
    const posBuf = viewBytes(light, lp.attributes.POSITION);
    const normBuf = viewBytes(light, lp.attributes.NORMAL);
    const lColBuf = viewBytes(light, lp.attributes.COLOR_0);
    const dColBuf = isDiff ? viewBytes(dark, dp.attributes.COLOR_0) : null;
    const count = posAcc.count;

    let posIdx, normIdx, lColIdx, dColIdx, idxIdx;

    if (lp.indices === undefined && count <= 65535) {
      // Lossless vertex deduplication across exact binary attributes.
      const map = new Map();
      const uniqueIndices = [];
      const indices = new Uint16Array(count);
      for (let v = 0; v < count; v++) {
        const o = v * 12;
        let key = posBuf.subarray(o, o + 12).toString('hex') +
          normBuf.subarray(o, o + 12).toString('hex') +
          lColBuf.subarray(o, o + 12).toString('hex');
        if (isDiff) key += dColBuf.subarray(o, o + 12).toString('hex');
        let idx = map.get(key);
        if (idx === undefined) {
          idx = uniqueIndices.length;
          map.set(key, idx);
          uniqueIndices.push(v);
        }
        indices[v] = idx;
      }
      const uCount = uniqueIndices.length;
      const stride = isDiff ? 48 : 36;
      const unindexedBytes = count * stride;
      const indexedBytes = uCount * stride + count * 2;
      if (uCount <= 65535 && indexedBytes < unindexedBytes) {
        const uPos = Buffer.allocUnsafe(uCount * 12);
        const uNorm = Buffer.allocUnsafe(uCount * 12);
        const uLCol = Buffer.allocUnsafe(uCount * 12);
        const uDCol = isDiff ? Buffer.allocUnsafe(uCount * 12) : null;
        for (let i = 0; i < uCount; i++) {
          const srcO = uniqueIndices[i] * 12;
          const dstO = i * 12;
          posBuf.copy(uPos, dstO, srcO, srcO + 12);
          normBuf.copy(uNorm, dstO, srcO, srcO + 12);
          lColBuf.copy(uLCol, dstO, srcO, srcO + 12);
          if (isDiff) dColBuf.copy(uDCol, dstO, srcO, srcO + 12);
        }
        const idxBuf = Buffer.from(indices.buffer, indices.byteOffset, indices.byteLength);
        posIdx = addAccessor(uPos, 5126, uCount, 'VEC3', 34962, posAcc.min, posAcc.max);
        normIdx = addAccessor(uNorm, 5126, uCount, 'VEC3', 34962);
        lColIdx = addAccessor(uLCol, 5126, uCount, 'VEC3', 34962);
        if (isDiff) dColIdx = addAccessor(uDCol, 5126, uCount, 'VEC3', 34962);
        idxIdx = addAccessor(idxBuf, 5123, count, 'SCALAR', 34963);
      }
    }

    if (posIdx === undefined) {
      posIdx = addAccessor(Buffer.from(posBuf), posAcc.componentType, count, posAcc.type, 34962, posAcc.min, posAcc.max);
      const normAcc = light.json.accessors[lp.attributes.NORMAL];
      normIdx = addAccessor(Buffer.from(normBuf), normAcc.componentType, normAcc.count, normAcc.type, 34962);
      const lColAcc = light.json.accessors[lp.attributes.COLOR_0];
      lColIdx = addAccessor(Buffer.from(lColBuf), lColAcc.componentType, lColAcc.count, lColAcc.type, 34962);
      if (isDiff) {
        const dColAcc = dark.json.accessors[dp.attributes.COLOR_0];
        dColIdx = addAccessor(Buffer.from(dColBuf), dColAcc.componentType, dColAcc.count, dColAcc.type, 34962);
      }
      if (lp.indices !== undefined) {
        const iAcc = light.json.accessors[lp.indices];
        idxIdx = addAccessor(Buffer.from(viewBytes(light, lp.indices)), iAcc.componentType, iAcc.count, iAcc.type, 34963);
      }
    }

    const prim = { attributes: { POSITION: posIdx, NORMAL: normIdx, COLOR_0: lColIdx }, material: lp.material };
    if (idxIdx !== undefined) prim.indices = idxIdx;
    meshes.push({ primitives: [prim] });

    if (isDiff) {
      const dPrim = { attributes: { POSITION: posIdx, NORMAL: normIdx, COLOR_0: dColIdx }, material: dp.material };
      if (idxIdx !== undefined) dPrim.indices = idxIdx;
      const darkMeshIdx = meshes.length;
      meshes.push({ primitives: [dPrim] });
      darkMeshMap.set(m, darkMeshIdx);
    }
  }

  // Update node hierarchy with theme_light/theme_dark and shadowN_light/shadowN_dark.
  const nodes = JSON.parse(JSON.stringify(light.json.nodes));
  for (const n of nodes) stripDefaultTrs(n);
  const worldIdx = nodes.findIndex(n => n.name === 'world');
  const world = nodes[worldIdx];
  const keptChildren = [];
  const lightThemeChildren = [];
  const darkThemeChildren = [];

  for (const childIdx of world.children) {
    const child = nodes[childIdx];
    const hasDiff = subtreeHasDifferingMesh(nodes, childIdx, diffMeshes);
    if (!hasDiff) {
      keptChildren.push(childIdx);
    } else if (/^shadow\d+$/.test(child.name || '') && Array.isArray(child.children) && child.children.length === 1) {
      // Dynamic shadow container: keep shadowN transform untouched, toggle its light/dark children.
      const lightChildIdx = child.children[0];
      nodes[lightChildIdx].name = `${child.name}_light`;
      const darkChildIdx = cloneSubtree(nodes, lightChildIdx, darkMeshMap, '');
      nodes[darkChildIdx].name = `${child.name}_dark`;
      child.children = [lightChildIdx, darkChildIdx];
      keptChildren.push(childIdx);
    } else {
      lightThemeChildren.push(childIdx);
      darkThemeChildren.push(cloneSubtree(nodes, childIdx, darkMeshMap, ''));
    }
  }

  const themeLightIdx = nodes.length;
  nodes.push({ name: 'theme_light', children: lightThemeChildren });
  const themeDarkIdx = nodes.length;
  nodes.push({ name: 'theme_dark', children: darkThemeChildren });
  world.children = [...keptChildren, themeLightIdx, themeDarkIdx];

  const scene = {
    asset: light.json.asset,
    extensionsUsed: light.json.extensionsUsed,
    cameras: light.json.cameras,
    materials: light.json.materials,
    meshes,
    nodes,
    scenes: light.json.scenes,
    scene: light.json.scene,
    accessors,
    bufferViews,
    buffers: []
  };

  const packed = encodeToyGlb(scene, chunks);
  fs.writeFileSync(lightPath, packed);
  fs.rmSync(darkPath, { force: true });
  console.log(`${baseName}: ${lightSize + darkSize} B (light ${lightSize} + dark ${darkSize}) -> ${packed.length} B (saved ${lightSize + darkSize - packed.length} B, ${Math.round((1 - packed.length / (lightSize + darkSize)) * 100)}%), diffMeshes=[${[...diffMeshes]}]`);
}

optimizePair('rolling');
optimizePair('blackhole');

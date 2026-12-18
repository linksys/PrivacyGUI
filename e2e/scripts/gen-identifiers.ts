import * as fs from 'fs';
import * as path from 'path';
import { mergeScans, renderIdentifierModule, scanIdentifiers, scanPartComponents, type PartComponents } from '../harness/identifier-scan';
import { APP_DIR } from '../harness/paths';

const SOURCE_DIRS = [path.join(APP_DIR, 'lib'), path.join(APP_DIR, 'plugins', 'widgets', 'lib')];
const OUT_FILE = path.join(__dirname, '..', 'harness', 'identifiers.generated.ts');

function dartFiles(dir: string): string[] {
  return fs.readdirSync(dir, { withFileTypes: true }).flatMap((entry) => {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) return dartFiles(full);
    return entry.name.endsWith('.dart') && !entry.name.endsWith('.g.dart') ? [full] : [];
  });
}

function main() {
  for (const dir of SOURCE_DIRS) {
    if (!fs.existsSync(dir)) throw new Error(`gen-identifiers: ${dir} does not exist; set APP_DIR to the app checkout`);
  }
  const sources = SOURCE_DIRS.flatMap(dartFiles).map((file) => fs.readFileSync(file, 'utf8'));
  const parts: PartComponents = {};
  for (const source of sources) {
    for (const [component, names] of Object.entries(scanPartComponents(source))) (parts[component] ??= []).push(...names);
  }
  const scan = mergeScans(sources.map((source) => scanIdentifiers(source, parts)));
  fs.writeFileSync(OUT_FILE, renderIdentifierModule(scan));
  console.log(`gen-identifiers: ${scan.literals.length} identifiers, ${scan.patterns.length} patterns -> ${path.relative(process.cwd(), OUT_FILE)}`);
}

main();

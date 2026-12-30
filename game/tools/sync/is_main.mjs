// game/tools/sync/is_main.mjs
// 判断一个 .mjs 是被「直接运行」（CLI）还是被 import（守卫/其它脚本复用 build 函数）。
// 目的：生成器与守卫共用同一份构造实现（AGENTS §15：一个能力一份数据面/一个实现）。
import fs from 'node:fs';
import { fileURLToPath } from 'node:url';

export function isMain(metaUrl) {
  try {
    if (!process.argv[1]) return false;
    const self = fs.realpathSync(fileURLToPath(metaUrl));
    const argv = fs.realpathSync(process.argv[1]);
    return process.platform === 'win32' ? self.toLowerCase() === argv.toLowerCase() : self === argv;
  } catch (error) {
    return false;
  }
}

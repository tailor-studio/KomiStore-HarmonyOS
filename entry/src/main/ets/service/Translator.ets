import {
  common
} from '@kit.AbilityKit';
import {
  util
} from '@kit.ArkTS';
import {
  fileIo as fs
} from '@kit.CoreFileKit';
import {
  Http,
  HttpTextResult
} from './Http';

interface WordTok {
  text: string;
  start: number;
  end: number;
}

interface TranslateTask {
  /** 该行在输出数组中的下标 */
  lineIndex: number;
  /** 列表/标题/引用前缀（原样保留） */
  prefix: string;
  /** 微软翻译用的正文（不保护品牌词，微软本身能正确保留 Windows / GitHub 等，译文更自然） */
  qMs: string;
  storeMs: string[];
  /** Google / MyMemory 兜底用的正文（保护品牌词与平台名，避免把 Windows 译成“窗户”） */
  qGoogle: string;
  storeGoogle: string[];
  /** 未翻译的原始整行，在线翻译全部失败时交给本地词库兜底 */
  original: string;
}

interface InlineProtected {
  q: string;
  store: string[];
}

interface MyMemoryData {
  translatedText?: string;
}

interface MyMemoryResult {
  responseData?: MyMemoryData;
  responseStatus?: number;
}

interface HeadingPair {
  en: string;
  zh: string;
}

interface EdgeTranslation {
  text?: string;
}

interface EdgeItem {
  translations?: EdgeTranslation[];
}

/**
 * README 自动中文翻译：
 * 主链路：在线神经翻译，优先微软 Edge 翻译（edge.microsoft.com，无鉴权、支持批量、国内可直连），
 *         失败时自动切换 Google 翻译（clients5.google.com）；
 * - 备选：MyMemory 免费翻译接口（前两者都不可用时逐行兜底）；
 * - 离线兜底：内置 ECDICT 基础词库 + README 精校词表，完全断网时仍可翻译；
 * - 代码块、行内代码、链接地址、HTML 标签、图片、品牌/技术名词使用占位符保护，
 *   翻译后再还原，不破坏 Markdown 表格、链接与排版；
 * - 已经是中文的行、引用式链接定义、徽章行、代码行原样保留；
 * - 译文按「仓库名 + 原文内容哈希」持久化缓存在应用沙箱，同一说明不会重复请求；
 * - 同一 README 更新后哈希变化会自动重新翻译，缓存最多保留 40 份。
 */
export class Translator {
  private static dict: Map<string, string> = new Map();
  private static loaded: boolean = false;
  private static cache: Map<string, string> = new Map();
  private static cacheDir: string = '';
  private static readonly MAX_CACHE_FILES: number = 40;
  private static readonly DICT_FILE: string = 'dict_en_zh.txt';
  private static readonly CURATED_FILE: string = 'dict_readme_zh.txt';
  private static readonly GOOGLE_URL: string = 'https://clients5.google.com/translate_a/t?client=dict-chrome-ex&sl=en&tl=zh-CN';
  private static readonly MYMEMORY_URL: string = 'https://api.mymemory.translated.net/get?langpair=en%7Czh-CN&q=';
  private static readonly EDGE_URL: string = 'https://edge.microsoft.com/translate/translatetext?from=en&to=zh-Hans&isEnterpriseClient=false';
  private static readonly EDGE_UA: string = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36 Edg/131.0.0.0';
  private static protectedTerms: Set<string> = Translator.buildProtectedTerms();
  private static neuralTermRegex: RegExp = Translator.buildNeuralTermRegex();

  /** 在线翻译时需要原样保留的品牌 / 平台 / 技术名词（只放不会误伤普通英文的词） */
  private static buildNeuralTerms(): string[] {
    return [
      'mac', 'macos', 'macbook pro', 'macbook air', 'macbook', 'imac', 'iphone', 'ipad', 'ipados', 'ios', 'watchos', 'tvos',
      'windows', 'win10', 'win11', 'linux', 'unix', 'ubuntu', 'debian', 'fedora', 'android', 'harmonyos', 'openharmony',
      'arkts', 'arkui', 'hvigor', 'ohpm', 'deveco', 'xcode', 'vscode', 'visual studio code', 'visual studio', 'jetbrains', 'intellij',
      'github actions', 'github pages', 'github', 'gitlab', 'gitee', 'git', 'npm', 'pnpm', 'yarn', 'nvm', 'nodejs', 'node.js',
      'electron', 'react native', 'react', 'vue', 'angular', 'svelte', 'next.js', 'nuxt', 'vite', 'webpack', 'tailwind', 'bootstrap',
      'flutter', 'dart', 'python', 'pip', 'conda', 'kotlin', 'swift', 'swiftui', 'objective-c', 'rust', 'cargo', 'golang',
      'php', 'ruby', 'perl', 'lua', 'dotnet', 'javascript', 'typescript', 'html', 'css', 'scss', 'sass', 'json', 'yaml', 'yml',
      'toml', 'xml', 'sql', 'markdown', 'readme', 'docker compose', 'docker', 'kubernetes', 'k8s', 'wsl', 'ssh', 'ssl', 'tls',
      'http2', 'http3', 'tcp', 'udp', 'ipv4', 'ipv6', 'dns', 'dhcp', 'sftp', 'webdav', 'sdk', 'cli', 'gui', 'url', 'uri',
      'rest', 'restful', 'graphql', 'websocket', 'webhook', 'oauth', 'oauth2', 'jwt', 'wi-fi direct', 'wi-fi', 'wifi', 'wlan',
      'bluetooth', 'nfc', 'usb', 'adb', 'hdc', 'fastboot', 'magisk', 'lsposed', 'ffmpeg', 'yt-dlp', 'mpv', 'vlc', 'obs',
      'chrome', 'chromium', 'firefox', 'safari', 'brave', 'telegram', 'discord', 'slack', 'reddit', 'twitter', 'youtube',
      'bilibili', 'douyin', 'cloudflare workers', 'cloudflare', 'vercel', 'netlify', 'heroku', 'aws', 'azure', 'gcp', 'aliyun',
      'upnp', 'mdns', 'zeroconf', 'qr code', 'pdf', 'zip', 'rar', '7z', 'tar', 'apk', 'aab', 'ipa', 'exe', 'msi', 'dmg', 'deb',
      'rpm', 'hap', 'appimage', 'gpl', 'mit', 'apache', 'bsd', 'mpl', 'openssl', 'electron-builder', 'hvigorw', 'localsend',
      'motrix', 'folia', 'uiverse', 'ci/cd'
    ];
  }

  private static buildNeuralTermRegex(): RegExp {
    const terms: string[] = Translator.buildNeuralTerms();
    terms.sort((a: string, b: string): number => b.length - a.length);
    const escaped: string[] = [];
    for (let i = 0; i < terms.length; i++) {
      escaped.push(terms[i].replace(/[.*+?^${}()|[\]\\]/g, '\\$&'));
    }
    return new RegExp('\\b(?:' + escaped.join('|') + ')\\b', 'gi');
  }

  /** 技术名词 / 品牌 / 平台名：保持原样，不按普通英文单词翻译 */
  private static buildProtectedTerms(): Set<string> {
    const s: Set<string> = new Set();
    const words: string[] = [
      'mac', 'macos', 'macbook', 'macbook pro', 'macbook air', 'imac', 'iphone', 'ipad', 'ipados', 'ios', 'watchos', 'tvos',
      'windows', 'win', 'win10', 'win11', 'linux', 'unix', 'ubuntu', 'debian', 'fedora', 'arch', 'android', 'harmonyos', 'harmony', 'openharmony',
      'arkts', 'arkui', 'hvigor', 'ohpm', 'deveco', 'xcode', 'vscode', 'visual studio', 'visual studio code', 'jetbrains', 'intellij',
      'github', 'gitlab', 'gitee', 'github actions', 'github pages', 'git', 'npm', 'pnpm', 'yarn', 'nvm', 'node', 'nodejs', 'node.js',
      'electron', 'react', 'react native', 'vue', 'angular', 'svelte', 'next.js', 'nuxt', 'vite', 'webpack', 'tailwind', 'bootstrap',
      'flutter', 'dart', 'python', 'pip', 'conda', 'java', 'kotlin', 'swift', 'swiftui', 'objective-c', 'rust', 'cargo', 'golang', 'go', 'php', 'ruby', 'perl', 'lua', 'c++', 'c#', '.net', 'dotnet',
      'javascript', 'typescript', 'js', 'ts', 'html', 'css', 'scss', 'sass', 'json', 'yaml', 'yml', 'toml', 'xml', 'sql', 'markdown', 'readme',
      'docker', 'docker compose', 'kubernetes', 'k8s', 'wsl', 'ssh', 'ssl', 'tls', 'http', 'https', 'http2', 'http3', 'tcp', 'udp', 'ip', 'ipv4', 'ipv6', 'dns', 'dhcp', 'ftp', 'sftp', 'smb', 'webdav',
      'api', 'sdk', 'cli', 'gui', 'ui', 'ux', 'url', 'uri', 'rest', 'restful', 'graphql', 'websocket', 'webhook', 'oauth', 'oauth2', 'jwt',
      'wi-fi', 'wifi', 'wi-fi direct', 'wlan', 'bluetooth', 'ble', 'nfc', 'usb', 'adb', 'hdc', 'fastboot', 'root', 'magisk', 'xposed', 'lsposed',
      'ffmpeg', 'yt-dlp', 'mpv', 'vlc', 'obs', 'chrome', 'chromium', 'firefox', 'edge', 'safari', 'brave', 'telegram', 'discord', 'slack', 'reddit', 'twitter', 'x', 'youtube', 'bilibili', 'douyin',
      'cloudflare', 'cloudflare workers', 'workers', 'vercel', 'netlify', 'heroku', 'aws', 'azure', 'gcp', 'aliyun', 'tencent cloud',
      'p2p', 'lan', 'nat', 'upnp', 'mdns', 'zeroconf', 'qr', 'qr code', 'pdf', 'zip', 'rar', '7z', 'tar', 'gz', 'apk', 'aab', 'ipa', 'exe', 'msi', 'dmg', 'deb', 'rpm', 'hap', 'appimage',
      'gpl', 'mit', 'apache', 'bsd', 'mpl', 'lgpl', 'cc', 'cc0', 'openssl', 'electron-builder', 'hvigorw', 'uiverse', 'folia', 'motrix', 'localsend'
    ];
    for (let i = 0; i < words.length; i++) {
      s.add(words[i]);
    }
    return s;
  }

  /** 把词库文本载入 map；后加载的精校词表会覆盖前面的词条 */
  private static loadDictFile(ctx: common.Context, fileName: string, map: Map<string, string>): void {
    try {
      const bytes: Uint8Array = ctx.resourceManager.getRawFileContentSync(fileName);
      const decoder: util.TextDecoder = util.TextDecoder.create('utf-8');
      const text: string = decoder.decodeToString(bytes);
      const lines: string[] = text.split('\n');
      for (let i = 0; i < lines.length; i++) {
        let line: string = lines[i];
        if (i === 0 && line.length > 0 && line.charCodeAt(0) === 0xFEFF) {
          line = line.substring(1);
        }
        if (line.length === 0 || line.charAt(0) === '#') {
          continue;
        }
        if (line.endsWith('\r')) {
          line = line.substring(0, line.length - 1);
        }
        const tab: number = line.indexOf('\t');
        if (tab > 0) {
          const key: string = Translator.normalizeKey(line.substring(0, tab));
          const val: string = line.substring(tab + 1).trim();
          if (key !== '') {
            map.set(key, val);
          }
        }
      }
    } catch (e) {
      // 精校词表缺失不影响基础词库使用
    }
  }

  /** 在页面启动时调用一次，把离线兜底词典读进内存，并准备译文缓存目录 */
  static init(ctx: common.Context): void {
    if (Translator.cacheDir === '') {
      try {
        const dir: string = ctx.filesDir + '/translate_cache';
        if (!fs.accessSync(dir)) {
          fs.mkdirSync(dir, true);
        }
        Translator.cacheDir = dir;
      } catch (e) {
        Translator.cacheDir = '';
      }
    }
    if (Translator.loaded) {
      return;
    }
    try {
      const map: Map<string, string> = new Map();
      Translator.loadDictFile(ctx, Translator.DICT_FILE, map);
      Translator.loadDictFile(ctx, Translator.CURATED_FILE, map);
      if (map.size > 0) {
        Translator.dict = map;
        Translator.loaded = true;
      }
    } catch (e) {
      Translator.loaded = false;
    }
  }

  static isReady(): boolean {
    return Translator.loaded && Translator.dict.size > 0;
  }

  /** 简单稳定的双哈希，用于生成缓存文件名；原文变化会得到不同的 key */
  private static hashString(s: string): string {
    let h1: number = 5381;
    let h2: number = 52711;
    for (let i = 0; i < s.length; i++) {
      const c: number = s.charCodeAt(i);
      h1 = (h1 * 33 + c) % 4294967291;
      h2 = (h2 * 131 + c) % 4294967279;
    }
    return Math.floor(h1).toString(16) + '_' + Math.floor(h2).toString(16);
  }

  static cacheKey(repoFullName: string, text: string): string {
    return 'v4_' + Translator.hashString(repoFullName + '|' + text) + '_' + text.length.toString();
  }

  static getCached(key: string): string {
    const v: string | undefined = Translator.cache.get(key);
    if (v !== undefined) {
      return v;
    }
    if (Translator.cacheDir === '') {
      return '';
    }
    try {
      const path: string = Translator.cacheDir + '/' + key + '.txt';
      if (fs.accessSync(path)) {
        const s: string = fs.readTextSync(path);
        if (s !== '') {
          Translator.cache.set(key, s);
          return s;
        }
      }
    } catch (e) {
      // 缓存损坏时当作未命中
    }
    return '';
  }

  static putCached(key: string, value: string): void {
    Translator.cache.set(key, value);
    if (Translator.cacheDir === '') {
      return;
    }
    try {
      const path: string = Translator.cacheDir + '/' + key + '.txt';
      const f: fs.File = fs.openSync(path, fs.OpenMode.WRITE_ONLY | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      try {
        fs.writeSync(f.fd, value);
      } finally {
        fs.closeSync(f);
      }
      Translator.pruneCacheDir();
    } catch (e) {
      // 写入缓存失败不影响翻译结果
    }
  }

  /** 限制缓存文件数量，避免长期使用后占用过多手机空间 */
  private static pruneCacheDir(): void {
    try {
      const names: string[] = fs.listFileSync(Translator.cacheDir);
      if (names.length <= Translator.MAX_CACHE_FILES) {
        return;
      }
      names.sort();
      const removeCount: number = names.length - Translator.MAX_CACHE_FILES;
      for (let i = 0; i < removeCount; i++) {
        try {
          fs.unlinkSync(Translator.cacheDir + '/' + names[i]);
        } catch (e2) {
          // 忽略单个文件删除失败
        }
      }
    } catch (e) {
      // 忽略
    }
  }

  private static hasCjk(text: string): boolean {
    for (let i = 0; i < text.length; i++) {
      const c: number = text.charCodeAt(i);
      if ((c >= 0x4E00 && c <= 0x9FFF) || (c >= 0x3400 && c <= 0x4DBF)) {
        return true;
      }
    }
    return false;
  }

  /** 判断一段文字是否已经以中文为主（中文说明无需再翻译） */
  static isMostlyChinese(text: string): boolean {
    // 先剔除代码块、行内代码、链接地址、图片语法、HTML 标签和 URL，只统计正文
    const clean: string = text
      .replace(/```[\s\S]*?```/g, ' ')
      .replace(/~~~[\s\S]*?~~~/g, ' ')
      .replace(/`[^`\n]*`/g, ' ')
      .replace(/!\[[^\]]*\]\([^)]*\)/g, ' ')
      .replace(/\[([^\]]*)\]\([^)]*\)/g, '$1')
      .replace(/<[^>\n]+>/g, ' ')
      .replace(/https?:\/\/\S+/g, ' ');
    let cjk: number = 0;
    let latin: number = 0;
    for (let i = 0; i < clean.length; i++) {
      const c: number = clean.charCodeAt(i);
      if ((c >= 0x4E00 && c <= 0x9FFF) || (c >= 0x3400 && c <= 0x4DBF)) {
        cjk++;
      } else if ((c >= 65 && c <= 90) || (c >= 97 && c <= 122)) {
        latin++;
      }
    }
    return cjk >= 8 && cjk * 2 >= latin;
  }

  private static normalizeKey(raw: string): string {
    return raw.toLowerCase()
      .replace(/’/g, '\'')
      .replace(/[‐‑‒–—]/g, '-')
      .replace(/\s+/g, ' ')
      .trim();
  }

  private static lookupWord(w: string): string | null {
    const low: string = Translator.normalizeKey(w);
    const direct: string | undefined = Translator.dict.get(low);
    if (direct !== undefined) {
      return direct;
    }
    // 常见词形变化回退：复数、过去式、进行时、副词等
    const tries: string[] = [];
    if (low.endsWith('\'s')) {
      tries.push(low.substring(0, low.length - 2));
    }
    if (low.endsWith('ies')) {
      tries.push(low.substring(0, low.length - 3) + 'y');
    }
    if (low.endsWith('es')) {
      tries.push(low.substring(0, low.length - 2));
    }
    if (low.endsWith('s')) {
      tries.push(low.substring(0, low.length - 1));
    }
    if (low.endsWith('ied')) {
      tries.push(low.substring(0, low.length - 3) + 'y');
    }
    if (low.endsWith('ed')) {
      tries.push(low.substring(0, low.length - 2));
      tries.push(low.substring(0, low.length - 1));
    }
    if (low.endsWith('ing')) {
      tries.push(low.substring(0, low.length - 3));
      tries.push(low.substring(0, low.length - 3) + 'e');
    }
    if (low.endsWith('ly')) {
      tries.push(low.substring(0, low.length - 2));
    }
    if (low.endsWith('er')) {
      tries.push(low.substring(0, low.length - 2));
      tries.push(low.substring(0, low.length - 1));
    }
    for (let i = 0; i < tries.length; i++) {
      const v: string | undefined = Translator.dict.get(tries[i]);
      if (v !== undefined) {
        return v;
      }
    }
    return null;
  }

  private static convertGap(gap: string): string {
    let out: string = '';
    for (let i = 0; i < gap.length; i++) {
      const c: string = gap.charAt(i);
      if (c === '.') {
        const prev: string = i > 0 ? gap.charAt(i - 1) : '';
        const next: string = i + 1 < gap.length ? gap.charAt(i + 1) : '';
        const prevDigit: boolean = prev >= '0' && prev <= '9';
        const nextDigit: boolean = next >= '0' && next <= '9';
        if (!prevDigit && !nextDigit) {
          out += '。';
        } else {
          out += c;
        }
        continue;
      }
      if (c === ',') {
        out += '，';
      } else if (c === ';') {
        out += '；';
      } else if (c === ':') {
        out += '：';
      } else if (c === '?') {
        out += '？';
      } else if (c === '!') {
        out += '！';
      } else if (c === '(') {
        out += '（';
      } else if (c === ')') {
        out += '）';
      } else {
        out += c;
      }
    }
    return out;
  }

  private static endsWithAlnum(s: string): boolean {
    if (s.length === 0) {
      return false;
    }
    const c: number = s.charCodeAt(s.length - 1);
    return (c >= 48 && c <= 57) || (c >= 65 && c <= 90) || (c >= 97 && c <= 122);
  }

  private static endsWithCjk(s: string): boolean {
    if (s.length === 0) {
      return false;
    }
    const c: number = s.charCodeAt(s.length - 1);
    return (c >= 0x4E00 && c <= 0x9FFF) || (c >= 0x3400 && c <= 0x4DBF);
  }

  /** 判断一个英文词是否属于“保持原样”的专名 / 缩写 / 技术标识 */
  private static isProtectedToken(raw: string): boolean {
    const key: string = Translator.normalizeKey(raw);
    if (Translator.protectedTerms.has(key)) {
      return true;
    }
    // 全大写缩写（API、HTTP、SDK 等）
    if (raw.length >= 2 && /^[A-Z]+$/.test(raw) && raw !== 'I' && raw !== 'A') {
      return true;
    }
    // 含数字或下划线的标识符（v2、http2、file_name 等）
    if (/[0-9_]/.test(raw)) {
      return true;
    }
    // 内部有大写的驼峰 / 品牌名（GitHub、MacOS、YouTube、iPhone 等）
    if (raw.length > 1 && /[A-Z]/.test(raw.substring(1)) && raw !== raw.toLowerCase()) {
      return true;
    }
    // 含义明确的普通词（包括标题/目录里首字母大写的词）照常翻译；
    // 产品名与品牌名由 protectedTerms 保护，未收录的专名查不到词典也会保留原文
    return false;
  }

  /** 清理词库释义：去掉词性/领域标记，只保留最常用的一条释义 */
  private static cleanZh(zh: string): string {
    let clean: string = zh
      .replace(/\[[^\]]*\]/g, '')
      .replace(/\b(?:n|v|vt|vi|adj|adv|prep|conj|pron|num|art|int|interj|abbr|aux|modal|pl|det|pref|suf|a)\.\s*/gi, '')
      .trim();
    const parts: string[] = clean.split('；');
    for (let i = 0; i < parts.length; i++) {
      const p: string = parts[i].trim();
      if (p !== '') {
        clean = p;
        break;
      }
    }
    return clean;
  }

  private static appendLatin(out: string, raw: string): string {
    if (out === '' || out.endsWith(' ')) {
      return out + raw;
    }
    if (Translator.endsWithAlnum(out) || Translator.endsWithCjk(out)) {
      return out + ' ' + raw;
    }
    return out + raw;
  }

  private static appendZh(out: string, zh: string): string {
    if (out === '') {
      return zh;
    }
    if (Translator.endsWithAlnum(out) && !out.endsWith(' ')) {
      return out + ' ' + zh;
    }
    return out + zh;
  }

  private static translatePlain(line: string): string {
    // 中文或中英混排句子原样保留，避免把已经翻译好的中文再翻坏
    if (Translator.hasCjk(line)) {
      return line;
    }
    const words: WordTok[] = [];
    // 连字符包含普通 - 与 Unicode 不换行连字符 ‑ / ‒ / – / —，保证 Wi‑Fi 不会被拆成 Wi 和 Fi
    const re: RegExp = /[A-Za-z][A-Za-z0-9'’_\-‐‑‒–—]*/g;
    let m: RegExpExecArray | null = re.exec(line);
    while (m !== null) {
      const w: WordTok = {
        text: m[0],
        start: m.index,
        end: m.index + m[0].length
      };
      words.push(w);
      m = re.exec(line);
    }
    if (words.length === 0) {
      return Translator.convertGap(line);
    }
    let out: string = '';
    let wi: number = 0;
    let last: number = 0;
    while (wi < words.length) {
      // 先尝试最多 6 个词的短语匹配（如 getting started / pull request / transfer files between devices）
      let matchedLen: number = 0;
      let matchedZh: string = '';
      const maxLen: number = Math.min(14, words.length - wi);
      for (let len = maxLen; len >= 2; len--) {
        const segStart: number = words[wi].start;
        const segEnd: number = words[wi + len - 1].end;
        const rawSeg: string = line.substring(segStart, segEnd);
        if (/[^A-Za-z0-9'’\-‐‑‒–— ]/.test(rawSeg)) {
          continue;
        }
        const norm: string = Translator.normalizeKey(rawSeg);
        if (norm.indexOf(' ') < 0) {
          continue;
        }
        const ph: string | undefined = Translator.dict.get(norm);
        if (ph !== undefined) {
          matchedLen = len;
          matchedZh = Translator.cleanZh(ph);
          const gap: string = Translator.convertGap(line.substring(last, segStart));
          if (out !== '' || !/^\s+$/.test(gap)) {
            out += gap;
          }
          if (matchedZh !== '') {
            out = Translator.appendZh(out, matchedZh);
          } else {
            // 短语词条为空（如 the / a / an）：直接省略
            out = out.replace(/ +$/, '');
          }
          last = segEnd;
          wi += len;
          break;
        }
      }
      if (matchedLen > 0) {
        continue;
      }

      const w: WordTok = words[wi];
      const wGap: string = Translator.convertGap(line.substring(last, w.start));
      if (out !== '' || !/^\s+$/.test(wGap)) {
        out += wGap;
      }
      const raw: string = w.text;
      let zh: string | null = null;
      if (!Translator.isProtectedToken(raw)) {
        zh = Translator.lookupWord(raw);
      }
      if (zh === null) {
        // 未收录的英文 / 技术名词：保留原文
        out = Translator.appendLatin(out, raw);
      } else if (zh !== '') {
        const clean: string = Translator.cleanZh(zh);
        if (clean === '' || clean.toLowerCase() === raw.toLowerCase()) {
          out = Translator.appendLatin(out, raw);
        } else {
          out = Translator.appendZh(out, clean);
        }
      }
      last = w.end;
      wi++;
    }
    out += Translator.convertGap(line.substring(last));
    out = out.replace(/[ \t]{2,}/g, ' ')
      .replace(/\s+([，。；：！？、）])/g, '$1')
      .replace(/([（，。；：！？、])\s+/g, '$1');
    for (let n = 0; n < 8; n++) {
      out = out.replace(/([\u4e00-\u9fff])\s+([\u4e00-\u9fff])/g, '$1$2');
    }
    return out;
  }

  /**
   * 翻译一行中的普通文本，保持行内代码 / Markdown 图片与链接地址 / HTML 标签 / 实体 / URL / 邮箱 / 文件路径 / 文件名 / emoji 短代码原样。
   * 只翻译链接显示文字，链接目标、图片地址、HTML 属性都不动，避免把 README 排版和链接翻坏。
   */
  private static translateInline(text: string): string {
    const re: RegExp = /(`[^`]+`|!\[[^\]]*\]\([^)\n]*\)|\]\([^)\n]*\)|\]\[[^\]]*\]|<[^>\n]+>|&(?:[A-Za-z]+|#\d+|#x[0-9A-Fa-f]+);|\[[ xX]\](?=\s)|https?:\/\/[^\s)）\]，。；、！？"']+|[\w.+-]+@[\w.-]+\.[A-Za-z]{2,}|:[A-Za-z0-9_+-]+:|@[A-Za-z0-9_.-]+|(?:\.{0,2}\/)?[A-Za-z0-9_.-]+\/[A-Za-z0-9_.\/-]+|[A-Za-z0-9_-]+\.[A-Za-z][A-Za-z0-9]{0,7})/g;
    let out: string = '';
    let last: number = 0;
    let m: RegExpExecArray | null = re.exec(text);
    while (m !== null) {
      const rawSeg: string = text.substring(last, m.index);
      let seg: string = Translator.translatePlain(rawSeg);
      // translatePlain 会去掉开头空白，这里按原文补回，避免行内代码/链接两侧粘连
      if (rawSeg.length > 0 && /^\s/.test(rawSeg) && seg.length > 0 && !/^\s/.test(seg)) {
        seg = ' ' + seg;
      }
      out += seg;
      out += m[0];
      last = m.index + m[0].length;
      m = re.exec(text);
    }
    const tail: string = text.substring(last);
    let tailSeg: string = Translator.translatePlain(tail);
    if (tail.length > 0 && /^\s/.test(tail) && tailSeg.length > 0 && !/^\s/.test(tailSeg)) {
      tailSeg = ' ' + tailSeg;
    }
    out += tailSeg;
    return out;
  }

  /** 代码样式的行不翻译，避免把命令、变量名翻乱 */
  private static looksLikeCode(line: string): boolean {
    const t: string = line.trim();
    if (t === '') {
      return false;
    }
    if (/^(?:\$ |>\s)?(?:npm|yarn|pnpm|npx|node|git|pip|pip3|python|python3|cargo|go |docker|kubectl|helm|brew|apt|apt-get|yum|dnf|curl|wget|cd |ls |mkdir|cp |mv |rm |chmod|chown|export |set |sudo|bash|sh |powershell|cmd|make|cmake|gradle|hvigor|ohpm|adb|hdc|flutter|dart|dotnet|mvn|rustup|conda|uv )\b/.test(t)) {
      return true;
    }
    if (/^(?:import|from|const|let|var|function|class|interface|struct|enum|def|return|if |for |while |public |private |protected |#include|#define|package |using )/.test(t)) {
      return true;
    }
    if (/^[{}()\[\];,.<>+=*/\\|-]+$/.test(t)) {
      return true;
    }
    const symbols: number = (t.match(/[{};=<>$|&\\]/g) || []).length;
    if (symbols >= 3 && t.length < 120) {
      return true;
    }
    return false;
  }

  private static translateLine(line: string): string {
    if (line.trim() === '') {
      return line;
    }
    // 已经包含汉字（纯中文 / 中英混排）的行整行保留，绝不二次翻译
    if (Translator.hasCjk(line)) {
      return line;
    }
    const trimmed: string = line.trim();
    // 分隔线 / 表格分隔行
    if (/^[-*_]{3,}$/.test(trimmed)) {
      return line;
    }
    if (/^\|?\s*:?-{2,}:?\s*(\|\s*:?-{2,}:?\s*)*\|?$/.test(trimmed)) {
      return line;
    }
    // Markdown 引用式链接定义：[id]: https://... 整行保留，翻译会破坏链接
    if (/^\s*\[[^\]]+\]:\s+\S+/.test(line)) {
      return line;
    }
    // 表格行：逐格翻译（放在代码检测之前，避免 | 符号被误判成代码）
    if (trimmed.startsWith('|') && trimmed.endsWith('|') && trimmed.split('|').length > 2) {
      const cells: string[] = line.split('|');
      for (let i = 0; i < cells.length; i++) {
        if (cells[i].trim() !== '') {
          cells[i] = ' ' + Translator.translateInline(cells[i].trim()) + ' ';
        }
      }
      return cells.join('|');
    }
    // 代码块 / 命令 / 只含符号的行：保留原文
    if (/^(```|~~~)/.test(trimmed) || Translator.looksLikeCode(line)) {
      return line;
    }
    // 列表前缀（- / * / 1.）保留
    const bullet: RegExpMatchArray | null = line.match(/^(\s*(?:[-*+]\s+|\d+[.)]\s+))/);
    if (bullet !== null) {
      const prefix: string = bullet[1];
      return prefix + Translator.translateInline(line.substring(prefix.length));
    }
    return Translator.translateInline(line);
  }

  private static addToken(store: string[], raw: string): string {
    store.push(raw);
    return '⟦' + (store.length - 1).toString() + '⟧';
  }

  /** 把行内代码、链接地址、HTML、URL、文件名等替换为占位符，翻译后再还原；protectTerms 控制是否额外保护品牌词 */
  private static protectInline(text: string, protectTerms: boolean): InlineProtected {
    const store: string[] = [];
    let t: string = text;
    // 行内代码整段保留
    t = t.replace(/`[^`\n]+`/g, (m: string): string => Translator.addToken(store, m));
    // 图片语法整段保留
    t = t.replace(/!\[[^\]\n]*\]\([^)\n]*\)/g, (m: string): string => Translator.addToken(store, m));
    // 链接目标：保留 [文字] 不动，把 ](url) 整体替换为一个占位符，
    // 避免微软/谷歌把 Markdown 的英文括号改成中文全角括号导致链接失效
    t = t.replace(/\]\([^)\n]*\)/g, (m: string): string => {
      if (m.length <= 2) {
        return m;
      }
      return ']' + Translator.addToken(store, m.substring(1));
    });
    // 引用式链接目标：[text][ref] 保留 [text]，把 ][ref] 整体替换为占位符
    t = t.replace(/\]\[[^\]\n]*\]/g, (m: string): string => {
      if (m.length <= 2) {
        return m;
      }
      return ']' + Translator.addToken(store, m.substring(1));
    });
    // HTML 标签、自动链接
    t = t.replace(/<[^>\n]+>/g, (m: string): string => Translator.addToken(store, m));
    // HTML 实体
    t = t.replace(/&(?:[A-Za-z][A-Za-z0-9]+|#\d+|#x[0-9A-Fa-f]+);/g, (m: string): string => Translator.addToken(store, m));
    // URL
    t = t.replace(/https?:\/\/[^\s<>"'）)\]]+/g, (m: string): string => Translator.addToken(store, m));
    // 邮箱
    t = t.replace(/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/g,
      (m: string): string => Translator.addToken(store, m));
    // 带扩展名的路径（避免误伤 and/or 这类普通短语）
    t = t.replace(/(?:\.{1,2}\/|\/)?[A-Za-z0-9_.-]+\/[A-Za-z0-9_.\/-]*\.[A-Za-z0-9]+/g,
      (m: string): string => Translator.addToken(store, m));
    // 文件名
    t = t.replace(/[A-Za-z0-9_-]+\.[A-Za-z][A-Za-z0-9]{0,7}\b/g,
      (m: string): string => Translator.addToken(store, m));
    // emoji 短代码
    t = t.replace(/:[A-Za-z0-9_+-]+:/g, (m: string): string => Translator.addToken(store, m));
    // @提及
    t = t.replace(/@[A-Za-z0-9_.-]+/g, (m: string): string => Translator.addToken(store, m));
    // 品牌 / 平台 / 技术名词（仅 Google / MyMemory 兜底时需要保护，微软能自然保留）
    if (protectTerms) {
      t = t.replace(Translator.neuralTermRegex, (m: string): string => Translator.addToken(store, m));
    }
    return { q: t, store: store };
  }

  /** 还原占位符；模型若吞掉某个占位符（会导致链接丢失）返回 null，交给备用方案 */
  private static restoreInline(translated: string, store: string[]): string | null {
    let out: string = '';
    let i: number = 0;
    let count: number = 0;
    while (i < translated.length) {
      const c: string = translated.charAt(i);
      if (c === '⟦') {
        const j: number = translated.indexOf('⟧', i + 1);
        if (j > i) {
          const digits: string = translated.substring(i + 1, j).trim();
          if (/^\d+$/.test(digits)) {
            const idx: number = parseInt(digits, 10);
            if (idx >= 0 && idx < store.length) {
              out += store[idx];
              count++;
              i = j + 1;
              continue;
            }
          }
        }
      }
      out += c;
      i++;
    }
    if (count < store.length) {
      return null;
    }
    return out;
  }

  /** 判断一行是否要翻译，并拆出前缀与需要翻译的正文 */
  private static buildTask(line: string, lineIndex: number): TranslateTask | null {
    const trimmed: string = line.trim();
    if (trimmed === '') {
      return null;
    }
    // 已经含中文的行（中英混排常见于中文 README）原样保留
    if (Translator.hasCjk(line)) {
      return null;
    }
    // 分隔线 / 表格分隔行
    if (/^[-*_]{3,}$/.test(trimmed)) {
      return null;
    }
    if (/^\|?\s*:?-{2,}:?\s*(\|\s*:?-{2,}:?\s*)*\|?$/.test(trimmed)) {
      return null;
    }
    // 引用式链接定义：[id]: https://... 整行保留，翻译会破坏链接
    if (/^\s*\[[^\]]+\]:\s+\S+/.test(line)) {
      return null;
    }
    // 徽章行、纯 HTML 注释行保留
    if (trimmed.indexOf('[![') >= 0 || trimmed.startsWith('<!--')) {
      return null;
    }
    if (/^<[^>\n]+>$/.test(trimmed)) {
      return null;
    }
    // 表格行单独放行，避免 | 符号被 looksLikeCode 误判成代码
    const isTableRow: boolean = trimmed.startsWith('|') && trimmed.endsWith('|') && trimmed.split('|').length > 2;
    // 代码块围栏 / 命令示例
    if (/^(```|~~~)/.test(trimmed) || (!isTableRow && Translator.looksLikeCode(line))) {
      return null;
    }
    let prefix: string = '';
    let body: string = line;
    // 标题前缀
    const heading: RegExpMatchArray | null = line.match(/^(\s{0,3}#{1,6}\s+)/);
    if (heading !== null) {
      prefix = heading[1];
      body = line.substring(prefix.length);
    } else {
      // 列表前缀（含任务列表 [x] / [ ]）
      const bullet: RegExpMatchArray | null = line.match(/^(\s*(?:[-*+]\s+|\d+[.)]\s+)(?:\[[ xX]\]\s+)?)/);
      if (bullet !== null) {
        prefix = bullet[1];
        body = line.substring(prefix.length);
      } else {
        // 引用前缀
        const quote: RegExpMatchArray | null = line.match(/^(\s*(?:>\s?)+)/);
        if (quote !== null) {
          prefix = quote[1];
          body = line.substring(prefix.length);
        }
      }
    }
    const bodyTrim: string = body.trim();
    if (bodyTrim === '') {
      return null;
    }
    const pMs: InlineProtected = Translator.protectInline(bodyTrim, false);
    const pGoogle: InlineProtected = Translator.protectInline(bodyTrim, true);
    // 保护后没有英文可译（例如纯图片、纯标签、纯链接行）就不发请求
    if (!/[A-Za-z]/.test(pMs.q) && !/[A-Za-z]/.test(pGoogle.q)) {
      return null;
    }
    return {
      lineIndex: lineIndex,
      prefix: prefix,
      qMs: pMs.q,
      storeMs: pMs.store,
      qGoogle: pGoogle.q,
      storeGoogle: pGoogle.store,
      original: line
    };
  }

  private static delay(ms: number): Promise<void> {
    return new Promise<void>((resolve: () => void) => {
      setTimeout(() => {
        resolve();
      }, ms);
    });
  }

  /** 微软 Edge 免费翻译端点：支持批量字符串数组，国内网络通常可直连 */
  private static async requestMicrosoft(qs: string[]): Promise<string[] | null> {
    if (qs.length === 0) {
      return null;
    }
    try {
      const headers: Record<string, string> = {
        'User-Agent': Translator.EDGE_UA,
        'Content-Type': 'application/json; charset=utf-8'
      };
      const resp: HttpTextResult = await Http.postJsonDirect(Translator.EDGE_URL, JSON.stringify(qs), headers, 15000);
      if (resp.status !== 200) {
        return null;
      }
      const data: EdgeItem[] = JSON.parse(resp.body) as EdgeItem[];
      if (!Array.isArray(data) || data.length !== qs.length) {
        return null;
      }
      const out: string[] = [];
      for (let i = 0; i < data.length; i++) {
        const item: EdgeItem = data[i];
        if (item.translations === undefined || item.translations.length === 0 ||
          item.translations[0].text === undefined) {
          return null;
        }
        out.push(item.translations[0].text as string);
      }
      return out;
    } catch (e) {
      return null;
    }
  }

  private static async requestGoogle(qs: string[]): Promise<string[] | null> {
    if (qs.length === 0) {
      return null;
    }
    let url: string = Translator.GOOGLE_URL;
    for (let i = 0; i < qs.length; i++) {
      url += '&q=' + encodeURIComponent(qs[i]);
    }
    try {
      const resp: HttpTextResult = await Http.getTextDirect(url, 15000);
      if (resp.status !== 200) {
        return null;
      }
      const raw: Object[] = JSON.parse(resp.body) as Object[];
      if (!Array.isArray(raw) || raw.length !== qs.length) {
        return null;
      }
      const out: string[] = [];
      for (let i = 0; i < raw.length; i++) {
        if (typeof raw[i] === 'string') {
          out.push(raw[i] as string);
        } else {
          return null;
        }
      }
      return out;
    } catch (e) {
      return null;
    }
  }

  private static splitForMyMemory(q: string): string[] {
    if (q.length <= 450) {
      return [q];
    }
    const parts: string[] = [];
    let rest: string = q;
    while (rest.length > 450) {
      let cut: number = rest.lastIndexOf('. ', 450);
      if (cut < 100) {
        cut = rest.lastIndexOf(' ', 450);
      }
      if (cut < 50) {
        cut = 450;
      }
      parts.push(rest.substring(0, cut + 1).trim());
      rest = rest.substring(cut + 1).trim();
    }
    if (rest !== '') {
      parts.push(rest);
    }
    return parts;
  }

  private static async requestMyMemory(q: string): Promise<string | null> {
    const chunks: string[] = Translator.splitForMyMemory(q);
    const parts: string[] = [];
    for (let i = 0; i < chunks.length; i++) {
      try {
        const url: string = Translator.MYMEMORY_URL + encodeURIComponent(chunks[i]);
        const resp: HttpTextResult = await Http.getTextDirect(url, 10000);
        if (resp.status !== 200) {
          return null;
        }
        const data: MyMemoryResult = JSON.parse(resp.body) as MyMemoryResult;
        let txt: string = '';
        if (data.responseData !== undefined && data.responseData.translatedText !== undefined) {
          txt = data.responseData.translatedText;
        }
        if (txt === '' || txt.toUpperCase().indexOf('MYMEMORY WARNING') >= 0 ||
          txt.toUpperCase().indexOf('QUERY LENGTH LIMIT') >= 0) {
          return null;
        }
        txt = txt.replace(/&quot;/g, '"').replace(/&#39;/g, '\'').replace(/&amp;/g, '&');
        parts.push(txt);
      } catch (e) {
        return null;
      }
    }
    return parts.join('');
  }

  /** 软件 README 常见章节标题的精校译法，避免机翻出现“建造 / 特征 / 笔记”这类不地道的词 */
  private static headingPairs(): HeadingPair[] {
    return [
      { en: 'features', zh: '功能特性' },
      { en: 'feature', zh: '功能特性' },
      { en: 'about', zh: '关于' },
      { en: 'table of contents', zh: '目录' },
      { en: 'contents', zh: '目录' },
      { en: 'toc', zh: '目录' },
      { en: 'getting started', zh: '快速开始' },
      { en: 'quick start', zh: '快速开始' },
      { en: 'quickstart', zh: '快速开始' },
      { en: 'install', zh: '安装' },
      { en: 'installation', zh: '安装' },
      { en: 'build', zh: '构建' },
      { en: 'building', zh: '构建' },
      { en: 'build from source', zh: '从源码构建' },
      { en: 'usage', zh: '使用方法' },
      { en: 'how it works', zh: '工作原理' },
      { en: 'configuration', zh: '配置' },
      { en: 'config', zh: '配置' },
      { en: 'license', zh: '许可证' },
      { en: 'licence', zh: '许可证' },
      { en: 'contributing', zh: '参与贡献' },
      { en: 'contribution', zh: '参与贡献' },
      { en: 'contributors', zh: '贡献者' },
      { en: 'acknowledgements', zh: '致谢' },
      { en: 'acknowledgments', zh: '致谢' },
      { en: 'credits', zh: '致谢' },
      { en: 'faq', zh: '常见问题' },
      { en: 'troubleshooting', zh: '故障排查' },
      { en: 'requirements', zh: '系统要求' },
      { en: 'system requirements', zh: '系统要求' },
      { en: 'screenshots', zh: '截图' },
      { en: 'screenshot', zh: '截图' },
      { en: 'download', zh: '下载' },
      { en: 'downloads', zh: '下载' },
      { en: 'support', zh: '支持' },
      { en: 'sponsors', zh: '赞助商' },
      { en: 'sponsor', zh: '赞助商' },
      { en: 'changelog', zh: '更新日志' },
      { en: 'roadmap', zh: '路线图' },
      { en: 'architecture', zh: '架构' },
      { en: 'development', zh: '开发' },
      { en: 'developing', zh: '开发' },
      { en: 'testing', zh: '测试' },
      { en: 'tests', zh: '测试' },
      { en: 'deployment', zh: '部署' },
      { en: 'deploy', zh: '部署' },
      { en: 'dependencies', zh: '依赖项' },
      { en: 'dependency hierarchy', zh: '依赖层次结构' },
      { en: 'command line interface', zh: '命令行界面' },
      { en: 'documentation', zh: '文档' },
      { en: 'docs', zh: '文档' },
      { en: 'examples', zh: '示例' },
      { en: 'example', zh: '示例' },
      { en: 'demo', zh: '演示' },
      { en: 'preview', zh: '预览' },
      { en: 'notes', zh: '说明' },
      { en: 'platform', zh: '平台' },
      { en: 'platforms', zh: '平台' },
      { en: 'status', zh: '状态' },
      { en: 'name', zh: '名称' },
      { en: 'version', zh: '版本' },
      { en: 'description', zh: '说明' },
      { en: 'file', zh: '文件' },
      { en: 'size', zh: '大小' },
      { en: 'os', zh: '操作系统' },
      { en: 'building', zh: '构建' },
      { en: 'portable mode', zh: '便携模式' },
      { en: 'hide on start', zh: '启动时隐藏' },
      { en: 'hide on launch', zh: '启动时隐藏' },
      { en: 'start hidden', zh: '启动时隐藏' },
      { en: 'start minimized', zh: '启动时最小化' },
      { en: 'translation', zh: '翻译' },
      { en: 'bug fixes and improvements', zh: '错误修复与改进' }
    ];
  }

  private static fixedHeading(line: string): string | null {
    const m: RegExpMatchArray | null = line.match(/^(\s{0,3})(#{1,6}\s+)(.+?)\s*$/);
    if (m === null) {
      return null;
    }
    let key: string = m[3].trim().toLowerCase();
    // 去掉标题末尾可能带的 emoji / 标点与手写锚点
    key = key.replace(/[：:]+$/, '').trim();
    const pairs: HeadingPair[] = Translator.headingPairs();
    for (let i = 0; i < pairs.length; i++) {
      if (pairs[i].en === key) {
        return m[1] + m[2] + pairs[i].zh;
      }
    }
    return null;
  }

  /** 目录里的链接项（如 - [Building](#building)）按精校标题词表翻译链接文字，保留地址不破坏跳转 */
  private static fixedLinkLine(line: string): string | null {
    const m: RegExpMatchArray | null = line.match(
      /^(\s*(?:[-*+]\s+|\d+[.)]\s+)?)\[([^\]\n]+)\]((?:\([^)\n]*\)|\[[^\]\n]*\]))\s*$/);
    if (m === null) {
      return null;
    }
    const key: string = m[2].trim().toLowerCase();
    const pairs: HeadingPair[] = Translator.headingPairs();
    for (let i = 0; i < pairs.length; i++) {
      if (pairs[i].en === key) {
        return m[1] + '[' + pairs[i].zh + ']' + m[3];
      }
    }
    return null;
  }

  /** 常见表格表头（后面紧跟 | --- | 分隔行）用精校译法，避免把 Notes 译成“笔记” */
  private static fixedTableHeader(line: string, nextLine: string): string | null {
    const trimmed: string = line.trim();
    if (!(trimmed.startsWith('|') && trimmed.endsWith('|'))) {
      return null;
    }
    if (!/^\|?\s*:?-{2,}:?\s*(\|\s*:?-{2,}:?\s*)*\|?$/.test(nextLine.trim())) {
      return null;
    }
    const cells: string[] = trimmed.split('|');
    if (cells.length < 4) {
      return null;
    }
    const pairs: HeadingPair[] = Translator.headingPairs();
    let changed: boolean = false;
    for (let i = 1; i < cells.length - 1; i++) {
      const cell: string = cells[i].trim();
      if (cell === '') {
        continue;
      }
      if (/^:?-{2,}:?$/.test(cell)) {
        cells[i] = ' --- ';
        continue;
      }
      const key: string = cell.toLowerCase().replace(/[：:]+$/, '').trim();
      let found: boolean = false;
      for (let j = 0; j < pairs.length; j++) {
        if (pairs[j].en === key) {
          cells[i] = ' ' + pairs[j].zh + ' ';
          changed = true;
          found = true;
          break;
        }
      }
      if (!found) {
        // 只要有一列不认识就整行交给在线翻译，避免中英混杂
        return null;
      }
    }
    if (!changed) {
      return null;
    }
    return cells.join('|');
  }

  /**
   * 把整篇 README 翻译为简体中文：
   * 优先微软 Edge 神经翻译（批量请求，国内网络通常可直连），失败时换 Google 翻译，再失败用 MyMemory 逐行兜底，仍失败则用本地离线词库兜底。
   * onProgress(done, total) 表示已完成的批次数。
   */
  static async translateToChinese(text: string, onProgress: (done: number, total: number) => void): Promise<string> {
    // 整篇已经以中文为主：直接返回原文，避免把中文说明里的英文术语再翻一遍
    if (Translator.isMostlyChinese(text)) {
      onProgress(1, 1);
      return text;
    }
    const lines: string[] = text.split('\n');
    const out: string[] = [];
    const tasks: TranslateTask[] = [];
    let inCode: boolean = false;
    for (let i = 0; i < lines.length; i++) {
      const line: string = lines[i];
      const t: string = line.trim();
      if (/^(```|~~~)/.test(t)) {
        inCode = !inCode;
        out.push(line);
        continue;
      }
      if (inCode) {
        out.push(line);
        continue;
      }
      // 目录链接项用精校标题词表翻译链接文字（如 Building → 构建），保留链接地址
      const fixedLink: string | null = Translator.fixedLinkLine(line);
      if (fixedLink !== null) {
        out.push(fixedLink);
        continue;
      }
      // 常见章节标题直接用精校译法，既准确又省一次网络请求
      const fixedZh: string | null = Translator.fixedHeading(line);
      if (fixedZh !== null) {
        out.push(fixedZh);
        continue;
      }
      if (i + 1 < lines.length) {
        const fixedHeader: string | null = Translator.fixedTableHeader(line, lines[i + 1]);
        if (fixedHeader !== null) {
          out.push(fixedHeader);
          continue;
        }
      }
      const task: TranslateTask | null = Translator.buildTask(line, out.length);
      if (task === null) {
        out.push(line);
      } else {
        out.push(line);
        tasks.push(task);
      }
    }
    if (tasks.length === 0) {
      onProgress(1, 1);
      return text;
    }
    // 按 URL 编码长度与条数分批，避免单次请求过长
    const batches: TranslateTask[][] = [];
    let cur: TranslateTask[] = [];
    let chars: number = 0;
    for (let i = 0; i < tasks.length; i++) {
      const task: TranslateTask = tasks[i];
      const cMs: number = encodeURIComponent(task.qMs).length + 4;
      const cGoogle: number = encodeURIComponent(task.qGoogle).length + 4;
      const cost: number = Math.max(cMs, cGoogle);
      if (cur.length > 0 && (cur.length >= 16 || chars + cost > 2400)) {
        batches.push(cur);
        cur = [];
        chars = 0;
      }
      cur.push(task);
      chars += cost;
    }
    if (cur.length > 0) {
      batches.push(cur);
    }
    const total: number = batches.length;
    let done: number = 0;
    onProgress(0, total);
    let microsoftOk: boolean = true;
    let googleOk: boolean = true;
    let myMemoryOk: boolean = true;
    for (let b = 0; b < batches.length; b++) {
      const batch: TranslateTask[] = batches[b];
      let translated: string[] | null = null;
      let fromMicrosoft: boolean = false;
      // 主通道：微软 Edge 翻译（无鉴权、支持数组批量，国内可访问；不保护品牌词，译文更自然）
      if (microsoftOk) {
        const qsMs: string[] = [];
        for (let i = 0; i < batch.length; i++) {
          qsMs.push(batch[i].qMs);
        }
        for (let attempt = 0; attempt < 2; attempt++) {
          translated = await Translator.requestMicrosoft(qsMs);
          if (translated !== null) {
            fromMicrosoft = true;
            break;
          }
          if (attempt === 0) {
            await Translator.delay(350);
          }
        }
        if (translated === null) {
          microsoftOk = false;
        }
      }
      // 备用通道：Google 翻译（使用保护了品牌词的文本）
      if (translated === null && googleOk) {
        const qsGoogle: string[] = [];
        for (let i = 0; i < batch.length; i++) {
          qsGoogle.push(batch[i].qGoogle);
        }
        for (let attempt = 0; attempt < 2; attempt++) {
          translated = await Translator.requestGoogle(qsGoogle);
          if (translated !== null) {
            break;
          }
          if (attempt === 0) {
            await Translator.delay(450);
          }
        }
        if (translated === null) {
          googleOk = false;
        }
      }
      for (let i = 0; i < batch.length; i++) {
        const task: TranslateTask = batch[i];
        let result: string | null = null;
        if (translated !== null && i < translated.length) {
          result = fromMicrosoft
            ? Translator.restoreInline(translated[i], task.storeMs)
            : Translator.restoreInline(translated[i], task.storeGoogle);
        }
        if (result === null && microsoftOk) {
          // 整批成功但个别行占位符丢失时，单独再用微软翻译一次
          const singleMs: string[] | null = await Translator.requestMicrosoft([task.qMs]);
          if (singleMs !== null && singleMs.length === 1) {
            result = Translator.restoreInline(singleMs[0], task.storeMs);
          }
        }
        if (result === null && googleOk) {
          const single: string[] | null = await Translator.requestGoogle([task.qGoogle]);
          if (single !== null && single.length === 1) {
            result = Translator.restoreInline(single[0], task.storeGoogle);
          }
        }
        if (result === null && myMemoryOk) {
          const mm: string | null = await Translator.requestMyMemory(task.qGoogle);
          if (mm !== null) {
            result = Translator.restoreInline(mm, task.storeGoogle);
            if (result === null) {
              myMemoryOk = false;
            }
          } else {
            // 网络不可用或额度用尽：后面所有行直接走本地词库，避免长时间等待
            myMemoryOk = false;
          }
        }
        let rendered: string = task.original;
        if (result !== null) {
          rendered = task.prefix + result.trim();
        } else if (Translator.isReady()) {
          rendered = Translator.translateLine(task.original);
        }
        out[task.lineIndex] = rendered;
      }
      done++;
      onProgress(done, total);
      if (b < batches.length - 1) {
        await Translator.delay(60);
      }
    }
    return out.join('\n').replace(/\n{3,}/g, '\n\n').trim();
  }
}
import {
  Asset,
  Release,
  Repo,
  emptyRepo,
  fileKind,
  formatCount,
  formatDate,
  formatSize,
  timeAgo
} from '../model/Models';
import {
  Translator
} from '../service/Translator';
import {
  ReadmeWebView
} from './ReadmeWebView';

/** 应用详情页：仓库信息；「版本与下载资源」+「README」两个标签页，README 支持自动翻译成中文 */
@Component
export struct RepoDetailView {
  @Prop repo: Repo = emptyRepo();
  @Prop releases: Release[] = [];
  @Prop @Watch('onReadmeChanged') readme: string = '';
  @Prop loading: boolean = false;
  @Prop errorMsg: string = '';
  @Prop downloadingUrl: string = '';
  /** 当前登录的 GitHub 账号（空表示未登录） */
  @Prop githubLogin: string = '';
  /** 当前仓库的 Star / Watch / Fork 状态 */
  @Prop starred: boolean = false;
  @Prop watching: boolean = false;
  @Prop forked: boolean = false;
  /** 正在执行的操作：star / fork / watch */
  @Prop actionBusy: string = '';
  onBack: () => void = () => {
  };
  onRetry: () => void = () => {
  };
  onDownload: (asset: Asset, tag: string) => void = () => {
  };
  onOpenUrl: (url: string) => void = () => {
  };
  /** README 里的链接：下载链接走软件内下载，普通链接走软件内网页打开 */
  onReadmeLink: (url: string) => void = () => {
  };
  onStar: () => void = () => {
  };
  onFork: () => void = () => {
  };
  onWatch: () => void = () => {
  };

  /** 当前标签页：0 = 版本与下载资源，1 = README */
  @State activeTab: number = 0;
  /** 自动翻译开关 */
  @State autoTranslate: boolean = true;
  /** 翻译后的中文内容 */
  @State translated: string = '';
  /** 是否显示原文 */
  @State showOriginal: boolean = false;
  /** 正在翻译 */
  @State translating: boolean = false;
  @State translateDone: number = 0;
  @State translateTotal: number = 0;
  @State translateError: string = '';
  private alive: boolean = true;
  private readmeKey: string = '';

  aboutToAppear(): void {
    if (this.readme !== '') {
      this.startTranslateIfNeeded();
    }
  }

  aboutToDisappear(): void {
    this.alive = false;
  }

  onReadmeChanged(): void {
    this.translated = '';
    this.showOriginal = false;
    this.translateError = '';
    this.translating = false;
    this.translateDone = 0;
    this.translateTotal = 0;
    this.readmeKey = '';
    if (this.autoTranslate && this.readme !== '') {
      this.startTranslateIfNeeded();
    }
  }

  private startTranslateIfNeeded(): void {
    const text: string = this.readme;
    if (text === '' || Translator.isMostlyChinese(text)) {
      return;
    }
    const key: string = Translator.cacheKey(this.repo.fullName, text);
    this.readmeKey = key;
    const cached: string = Translator.getCached(key);
    if (cached !== '') {
      this.translated = cached;
      return;
    }
    if (this.translating) {
      return;
    }
    this.translateReadme();
  }

  private async translateReadme(): Promise<void> {
    const text: string = this.readme;
    if (text === '') {
      return;
    }
    const key: string = Translator.cacheKey(this.repo.fullName, text);
    this.readmeKey = key;
    this.translating = true;
    this.translateError = '';
    this.translateDone = 0;
    this.translateTotal = 0;
    try {
      const res: string = await Translator.translateToChinese(text, (done: number, total: number) => {
        if (this.alive) {
          this.translateDone = done;
          this.translateTotal = total;
        }
      });
      if (!this.alive) {
        return;
      }
      Translator.putCached(key, res);
      if (this.readmeKey === key) {
        this.translated = res;
        this.showOriginal = false;
      }
    } catch (e) {
      if (this.alive) {
        const err = e as Error;
        this.translateError = err.message === undefined ? '翻译失败，请稍后重试' : err.message;
      }
    }
    if (this.alive) {
      this.translating = false;
    }
  }

  private onAutoTranslateChange(isOn: boolean): void {
    this.autoTranslate = isOn;
    if (isOn) {
      if (this.translated === '' && !this.translating) {
        this.startTranslateIfNeeded();
      }
    }
  }

  private translatePercent(): number {
    if (this.translateTotal <= 0) {
      return 0;
    }
    return Math.floor(this.translateDone * 100 / this.translateTotal);
  }

  private visibleReleases(): Release[] {
    if (this.releases.length > 5) {
      return this.releases.slice(0, 5);
    }
    return this.releases;
  }

  private statLine(): string {
    let s: string = '★ ' + formatCount(this.repo.stars) + '   ⑂ ' + formatCount(this.repo.forks) + '   ⚠ ' + formatCount(this.repo.issues);
    if (this.repo.language !== '') {
      s += '   ● ' + this.repo.language;
    }
    return s;
  }

  @Builder
  RepoActions() {
    Column() {
      Row() {
        Button(this.actionBusy === 'star' ? '处理中…' : (this.starred ? '★ 已 Star' : '☆ Star'))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.starred ? $r('app.color.on_accent') : $r('app.color.text'))
          .backgroundColor(this.starred ? $r('app.color.accent') : $r('app.color.card_light'))
          .height(36)
          .borderRadius(18)
          .layoutWeight(1)
          .enabled(this.actionBusy === '')
          .onClick(() => {
            this.onStar();
          })

        Button(this.actionBusy === 'fork' ? '处理中…' : (this.forked ? '⑂ 已 Fork' : '⑂ Fork'))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.forked ? $r('app.color.on_accent') : $r('app.color.text'))
          .backgroundColor(this.forked ? $r('app.color.accent') : $r('app.color.card_light'))
          .height(36)
          .borderRadius(18)
          .layoutWeight(1)
          .margin({ left: 8 })
          .enabled(this.actionBusy === '')
          .onClick(() => {
            this.onFork();
          })

        Button(this.actionBusy === 'watch' ? '处理中…' : (this.watching ? '◉ 已订阅' : '◉ Watch'))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.watching ? $r('app.color.on_accent') : $r('app.color.text'))
          .backgroundColor(this.watching ? $r('app.color.accent') : $r('app.color.card_light'))
          .height(36)
          .borderRadius(18)
          .layoutWeight(1)
          .margin({ left: 8 })
          .enabled(this.actionBusy === '')
          .onClick(() => {
            this.onWatch();
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.githubLogin === '') {
        Text('登录 GitHub 后可点 Star、Fork、Watch 订阅（点任意按钮会提示登录）')
          .fontSize(11)
          .fontColor($r('app.color.text_dim'))
          .width('100%')
          .margin({ top: 6 })
      } else {
        Text('当前登录：@' + this.githubLogin)
          .fontSize(11)
          .fontColor($r('app.color.text_dim'))
          .width('100%')
          .margin({ top: 6 })
      }
    }
    .width('100%')
    .margin({ top: 12 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  ReleaseSection() {
    Column() {
      if (this.loading) {
        Column() {
          LoadingProgress()
            .width(36)
            .height(36)
            .color($r('app.color.accent'))
          Text('正在获取版本列表与说明文档…')
            .fontSize(13)
            .fontColor($r('app.color.text_dim'))
            .margin({ top: 8 })
        }
        .width('100%')
        .padding({ top: 26, bottom: 26 })
      } else if (this.errorMsg !== '') {
        Column() {
          Text('获取版本失败')
            .fontSize(15)
            .fontColor($r('app.color.text'))
          Text(this.errorMsg)
            .fontSize(12)
            .fontColor($r('app.color.bad'))
            .margin({ top: 6 })
            .textAlign(TextAlign.Center)
          Button('重试')
            .fontSize(13)
            .fontColor($r('app.color.on_accent'))
            .backgroundColor($r('app.color.accent'))
            .height(36)
            .borderRadius(18)
            .padding({ left: 22, right: 22 })
            .margin({ top: 12 })
            .onClick(() => {
              this.onRetry();
            })
        }
        .width('100%')
        .padding({ top: 20, bottom: 20 })
        .alignItems(HorizontalAlign.Center)
      } else if (this.releases.length === 0) {
        Text('这个仓库还没有发布 Release，暂时没有可下载的资源。可以点右上角「浏览器」直接打开仓库主页。')
          .fontSize(13)
          .fontColor($r('app.color.text_dim'))
          .width('100%')
          .padding(14)
          .backgroundColor($r('app.color.card'))
          .borderRadius(14)
          .lineHeight(19)
      } else {
        ForEach(this.visibleReleases(), (r: Release) => {
          Column() {
            Row() {
              Text(r.tag)
                .fontSize(16)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.text'))
              if (r.prerelease) {
                Text('预发布')
                  .fontSize(10)
                  .fontColor($r('app.color.on_accent'))
                  .backgroundColor($r('app.color.accent'))
                  .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                  .borderRadius(8)
                  .margin({ left: 6 })
              }
              Blank()
              Text(formatDate(r.publishedAt))
                .fontSize(12)
                .fontColor($r('app.color.text_dim'))
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            if (r.name !== '' && r.name !== r.tag) {
              Text(r.name)
                .fontSize(13)
                .fontColor($r('app.color.text_dim'))
                .width('100%')
                .margin({ top: 4 })
            }

            if (r.body !== '') {
              Text(r.body)
                .fontSize(12)
                .fontColor($r('app.color.text_dim'))
                .lineHeight(17)
                .maxLines(4)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
                .margin({ top: 8 })
            }

            if (r.assets.length === 0) {
              Text('该版本没有上传可下载的附件')
                .fontSize(12)
                .fontColor($r('app.color.text_dim'))
                .width('100%')
                .margin({ top: 10 })
            } else {
              ForEach(r.assets, (a: Asset) => {
                Row() {
                  Column() {
                    Text(a.name)
                      .fontSize(13)
                      .fontWeight(FontWeight.Medium)
                      .fontColor($r('app.color.text'))
                      .maxLines(2)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .width('100%')
                    Text(fileKind(a.name) + ' · ' + formatSize(a.size) + (a.downloadCount > 0 ? ' · 下载 ' + formatCount(a.downloadCount) : ''))
                      .fontSize(11)
                      .fontColor($r('app.color.text_dim'))
                      .margin({ top: 3 })
                      .width('100%')
                    if (a.digest !== '') {
                      Text('✓ 带 SHA-256 校验')
                        .fontSize(10)
                        .fontColor($r('app.color.ok'))
                        .margin({ top: 3 })
                    }
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)

                  Button('下载')
                    .fontSize(13)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.on_accent'))
                    .backgroundColor($r('app.color.accent'))
                    .height(34)
                    .borderRadius(17)
                    .padding({ left: 16, right: 16 })
                    .margin({ left: 10 })
                    .onClick(() => {
                      this.onDownload(a, r.tag);
                    })
                }
                .width('100%')
                .padding(12)
                .backgroundColor($r('app.color.card_light'))
                .borderRadius(12)
                .margin({ top: 10 })
                .alignItems(VerticalAlign.Center)
              }, (a: Asset) => r.tag + '_' + a.name)
            }
          }
          .width('100%')
          .padding(14)
          .backgroundColor($r('app.color.card'))
          .borderRadius(16)
          .margin({ top: 10 })
          .alignItems(HorizontalAlign.Start)
        }, (r: Release) => r.tag)
      }
    }
    .width('100%')
  }

  @Builder
  ReadmeSection() {
    Column() {
      if (this.loading) {
        Column() {
          LoadingProgress()
            .width(36)
            .height(36)
            .color($r('app.color.accent'))
          Text('正在获取说明文档…')
            .fontSize(13)
            .fontColor($r('app.color.text_dim'))
            .margin({ top: 8 })
        }
        .width('100%')
        .padding({ top: 26, bottom: 26 })
      } else if (this.readme === '') {
        Text('这个仓库没有提供 README 说明文档。可以点右上角「浏览器」查看仓库主页。')
          .fontSize(13)
          .fontColor($r('app.color.text_dim'))
          .width('100%')
          .padding(14)
          .backgroundColor($r('app.color.card'))
          .borderRadius(14)
          .lineHeight(19)
      } else {
        // 翻译工具栏
        Column() {
          Row() {
            Text('自动翻译成中文（智能翻译）')
              .fontSize(14)
              .fontColor($r('app.color.text'))
              .layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.autoTranslate })
              .selectedColor($r('app.color.accent'))
              .onChange((isOn: boolean) => {
                this.onAutoTranslateChange(isOn);
              })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Text('优先使用在线神经翻译，语句更通顺；译文缓存在本地，同一说明不会重复请求；断网或服务不可用时自动使用内置本地词库。')
            .fontSize(11)
            .fontColor($r('app.color.text_dim'))
            .width('100%')
            .margin({ top: 4 })

          if (this.translating) {
            Row() {
              LoadingProgress()
                .width(18)
                .height(18)
                .color($r('app.color.accent'))
              Text(this.translateTotal > 0
                ? '正在翻译… ' + this.translateDone.toString() + ' / ' + this.translateTotal.toString() + ' 批'
                : '正在准备翻译…')
                .fontSize(12)
                .fontColor($r('app.color.accent'))
                .margin({ left: 8 })
                .layoutWeight(1)
            }
            .width('100%')
            .margin({ top: 8 })
            .alignItems(VerticalAlign.Center)

            if (this.translateTotal > 0) {
              Progress({ value: this.translatePercent(), total: 100, type: ProgressType.Linear })
                .color($r('app.color.accent'))
                .backgroundColor($r('app.color.card_light'))
                .width('100%')
                .height(4)
                .margin({ top: 8 })
            }
          } else if (this.translateError !== '') {
            Row() {
              Text(this.translateError)
                .fontSize(12)
                .fontColor($r('app.color.bad'))
                .layoutWeight(1)
              Button('重新翻译')
                .fontSize(12)
                .fontColor($r('app.color.on_accent'))
                .backgroundColor($r('app.color.accent'))
                .height(30)
                .borderRadius(15)
                .padding({ left: 12, right: 12 })
                .margin({ left: 8 })
                .onClick(() => {
                  this.translateReadme();
                })
            }
            .width('100%')
            .margin({ top: 8 })
            .alignItems(VerticalAlign.Center)
          } else if (this.translated !== '') {
            Row() {
              Text(this.showOriginal ? '当前显示：原文' : '已翻译为中文（译文已缓存到本地）')
                .fontSize(12)
                .fontColor($r('app.color.ok'))
                .layoutWeight(1)
              Button(this.showOriginal ? '查看译文' : '查看原文')
                .fontSize(12)
                .fontColor($r('app.color.accent'))
                .backgroundColor($r('app.color.card_light'))
                .height(30)
                .borderRadius(15)
                .padding({ left: 12, right: 12 })
                .onClick(() => {
                  this.showOriginal = !this.showOriginal;
                })
              Button('重新翻译')
                .fontSize(12)
                .fontColor($r('app.color.text_dim'))
                .backgroundColor($r('app.color.card_light'))
                .height(30)
                .borderRadius(15)
                .padding({ left: 12, right: 12 })
                .margin({ left: 8 })
                .onClick(() => {
                  this.translateReadme();
                })
            }
            .width('100%')
            .margin({ top: 8 })
            .alignItems(VerticalAlign.Center)
          } else if (Translator.isMostlyChinese(this.readme)) {
            Text('该说明以中文为主，无需翻译')
              .fontSize(12)
              .fontColor($r('app.color.text_dim'))
              .width('100%')
              .margin({ top: 8 })
          } else if (!this.autoTranslate) {
            Row() {
              Text('已关闭自动翻译')
                .fontSize(12)
                .fontColor($r('app.color.text_dim'))
                .layoutWeight(1)
              Button('翻译成中文')
                .fontSize(12)
                .fontColor($r('app.color.on_accent'))
                .backgroundColor($r('app.color.accent'))
                .height(30)
                .borderRadius(15)
                .padding({ left: 12, right: 12 })
                .onClick(() => {
                  this.translateReadme();
                })
            }
            .width('100%')
            .margin({ top: 8 })
            .alignItems(VerticalAlign.Center)
          }
        }
        .width('100%')
        .padding(14)
        .backgroundColor($r('app.color.card'))
        .border({ width: 1, color: $r('app.color.border') })
        .borderRadius(16)
        .alignItems(HorizontalAlign.Start)

        Column() {
          ReadmeWebView({
            markdown: this.showOriginal || this.translated === '' ? this.readme : this.translated,
            owner: this.repo.ownerLogin,
            repo: this.repo.name,
            branch: this.repo.defaultBranch,
            onOpenLink: (url: string) => {
              this.onReadmeLink(url);
            }
          })
            .width('100%')
            .layoutWeight(1)
        }
        .width('100%')
        .layoutWeight(1)
        .backgroundColor($r('app.color.bg'))
        .border({ width: 1, color: $r('app.color.border') })
        .borderRadius(16)
        .clip(true)
        .margin({ top: 10 })
      }
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder
  RepoOverview() {
    // ===== 仓库概览 =====
    Column() {
      Row() {
        Text(this.repo.name)
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text'))
          .layoutWeight(1)
        if (this.repo.latestReleaseTag !== '') {
          Text(this.repo.latestReleaseTag)
            .fontSize(12)
            .fontColor($r('app.color.accent'))
            .backgroundColor($r('app.color.selected_bg'))
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .borderRadius(10)
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.repo.description !== '') {
        Text(this.repo.description)
          .fontSize(14)
          .fontColor($r('app.color.text_dim'))
          .lineHeight(20)
          .width('100%')
          .margin({ top: 8 })
      }

      Text(this.statLine())
        .fontSize(13)
        .fontColor($r('app.color.text_dim'))
        .width('100%')
        .margin({ top: 12 })

      this.RepoActions()

      Row() {
        if (this.repo.licenseName !== '') {
          Text(this.repo.licenseName)
            .fontSize(11)
            .fontColor($r('app.color.text_dim'))
            .backgroundColor($r('app.color.card_light'))
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .borderRadius(10)
            .margin({ right: 6 })
        }
        if (this.repo.downloadCount > 0) {
          Text('累计下载 ' + formatCount(this.repo.downloadCount))
            .fontSize(11)
            .fontColor($r('app.color.text_dim'))
            .backgroundColor($r('app.color.card_light'))
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .borderRadius(10)
            .margin({ right: 6 })
        }
        Text('更新于 ' + timeAgo(this.repo.updatedAt))
          .fontSize(11)
          .fontColor($r('app.color.text_dim'))
          .backgroundColor($r('app.color.card_light'))
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .borderRadius(10)
      }
      .width('100%')
      .margin({ top: 10 })

      if (this.repo.topics.length > 0) {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.repo.topics, (t: string) => {
            Text('#' + t)
              .fontSize(11)
              .fontColor($r('app.color.accent'))
              .margin({ right: 8, top: 8 })
          }, (t: string) => t)
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding(16)
    .backgroundColor($r('app.color.card'))
    .borderRadius(18)
    .border({ width: 1, color: $r('app.color.border') })
    .shadow({ radius: 18, color: '#18000000', offsetY: 4 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  TabSwitch() {
    // ===== 两个标签页：版本与下载资源 / README =====
    Row() {
      Text('版本与下载资源')
        .fontSize(14)
        .fontWeight(this.activeTab === 0 ? FontWeight.Bold : FontWeight.Regular)
        .fontColor(this.activeTab === 0 ? $r('app.color.on_accent') : $r('app.color.text_dim'))
        .backgroundColor(this.activeTab === 0 ? $r('app.color.accent') : Color.Transparent)
        .textAlign(TextAlign.Center)
        .height(36)
        .borderRadius(18)
        .layoutWeight(1)
        .animation({ duration: 160, curve: Curve.EaseOut })
        .onClick(() => {
          this.activeTab = 0;
        })
      Text('README')
        .fontSize(14)
        .fontWeight(this.activeTab === 1 ? FontWeight.Bold : FontWeight.Regular)
        .fontColor(this.activeTab === 1 ? $r('app.color.on_accent') : $r('app.color.text_dim'))
        .backgroundColor(this.activeTab === 1 ? $r('app.color.accent') : Color.Transparent)
        .textAlign(TextAlign.Center)
        .height(36)
        .borderRadius(18)
        .layoutWeight(1)
        .margin({ left: 4 })
        .animation({ duration: 160, curve: Curve.EaseOut })
        .onClick(() => {
          this.activeTab = 1;
        })
    }
    .width('100%')
    .padding(4)
    .backgroundColor($r('app.color.card_light'))
    .border({ width: 1, color: $r('app.color.border') })
    .borderRadius(22)
    .margin({ top: this.activeTab === 0 ? 14 : 6, bottom: 8 })
  }

  build() {
    Column() {
      // 顶部导航
      Row() {
        Text('‹ 返回')
          .fontSize(15)
          .fontColor($r('app.color.accent'))
          .padding({ top: 8, bottom: 8, right: 10 })
          .onClick(() => {
            this.onBack();
          })
        Text(this.repo.fullName)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
        Text('浏览器')
          .fontSize(14)
          .fontColor($r('app.color.accent'))
          .padding({ top: 8, bottom: 8, left: 10 })
          .onClick(() => {
            this.onOpenUrl(this.repo.htmlUrl);
          })
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 4, bottom: 4 })
      .alignItems(VerticalAlign.Center)

      if (this.activeTab === 0) {
        Scroll() {
          Column() {
            this.RepoOverview()
            this.TabSwitch()
            this.ReleaseSection()
            Blank().height(24)
          }
          .width('100%')
          .padding({ left: 14, right: 14 })
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      } else {
        // README 标签页：标签栏固定在顶部，下面整块区域交给 Web 渲染，由 Web 自己滚动，排版接近 GitHub 原页面
        Column() {
          this.TabSwitch()
          this.ReadmeSection()
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: 14, right: 14 })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.surface'))
  }
}
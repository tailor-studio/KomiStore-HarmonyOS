import {
  inputMethod
} from '@kit.IMEKit';
import {
  Api
} from '../service/Api';
import {
  Repo,
  SearchPage,
  formatCount
} from '../model/Models';
import {
  RepoCard
} from './RepoCard';

interface SortOption {
  key: string;
  label: string;
}

const SORT_OPTIONS: SortOption[] = [
  { key: 'relevance', label: '最佳匹配' },
  { key: 'stars', label: '最多星标' },
  { key: 'updated', label: '最近更新' },
  { key: 'releases', label: '最新发布' }
];

/** 搜索页：按关键词搜索 GitHub 仓库（经 Komi 开源后端） */
@Component
export struct SearchView {
  /** 登录 GitHub 后传入 Token，可提高官方搜索接口的请求限额 */
  @Prop githubToken: string = '';
  /** 搜索屏蔽关键词设置（来自设置页，修改后自动重新过滤当前结果） */
  @Prop @Watch('onBlockedKeywordsChanged') blockedKeywordsText: string = '';
  onOpen: (repo: Repo) => void = () => {
  };
  onOpenSettings: () => void = () => {
  };
  @State query: string = '';
  @State sort: string = 'relevance';
  @State results: Repo[] = [];
  @State loading: boolean = false;
  @State errorMsg: string = '';
  @State searched: boolean = false;
  @State endReached: boolean = false;
  @State totalShown: number = 0;
  @State totalCount: number = 0;
  @State hiddenCount: number = 0;
  @State source: string = '';
  @State refreshing: boolean = false;
  private pageOffset: number = 0;

  /** 设置页保存屏蔽关键词后，若当前已有搜索结果则自动重新搜索过滤 */
  private onBlockedKeywordsChanged(): void {
    if (this.searched && this.query.trim() !== '' && !this.loading) {
      this.doSearch(true);
    }
  }

  /** 解析屏蔽关键词：支持换行、中英文逗号、分号分隔，统一小写去重 */
  private parseBlockedKeywords(): string[] {
    const raw: string = this.blockedKeywordsText === undefined ? '' : this.blockedKeywordsText;
    const parts: string[] = raw.split(/[\r\n,，;；]+/);
    const out: string[] = [];
    for (let i = 0; i < parts.length; i++) {
      const k: string = parts[i].trim().toLowerCase();
      if (k !== '' && out.indexOf(k) < 0) {
        out.push(k);
      }
    }
    return out;
  }

  /** 仓库名、作者、描述、标签任意一项包含屏蔽词即过滤 */
  private isRepoBlocked(repo: Repo, keywords: string[]): boolean {
    if (keywords.length === 0) {
      return false;
    }
    let hay: string = (repo.fullName + ' ' + repo.name + ' ' + repo.ownerLogin + ' ' + repo.description).toLowerCase();
    if (repo.topics !== undefined && repo.topics !== null) {
      hay += ' ' + repo.topics.join(' ').toLowerCase();
    }
    for (let i = 0; i < keywords.length; i++) {
      if (hay.indexOf(keywords[i]) >= 0) {
        return true;
      }
    }
    return false;
  }

  /** 点击搜索后收起手机软键盘，避免键盘挡住搜索结果 */
  private hideKeyboard(): void {
    try {
      this.getUIContext().getFocusController().clearFocus();
    } catch (e) {
      // 忽略失焦异常
    }
    try {
      inputMethod.getController().stopInputSession().catch(() => {
        // 忽略收起键盘异常
      });
    } catch (e) {
      // 忽略输入法控制器异常
    }
  }

  private async doSearch(reset: boolean): Promise<void> {
    const q: string = this.query.trim();
    if (q === '') {
      this.errorMsg = '请输入搜索关键词';
      return;
    }
    if (this.loading) {
      return;
    }
    this.loading = true;
    if (reset) {
      this.pageOffset = 0;
      this.errorMsg = '';
      this.endReached = false;
      this.totalCount = 0;
      this.totalShown = 0;
      this.hiddenCount = 0;
      this.source = '';
    }
    try {
      const blocked: string[] = this.parseBlockedKeywords();
      // 屏蔽后若本页可见结果不足 8 条且还有后续页，自动最多连拉 4 页补齐，避免页面显得空荡
      let rounds: number = 0;
      while (rounds < 4) {
        const page: SearchPage = await Api.search(q, this.sort, 20, this.pageOffset, this.githubToken);
        const raw: Repo[] = page.items;
        let visibleAdded: number = 0;
        let hiddenAdded: number = 0;
        if (reset && rounds === 0) {
          const filtered: Repo[] = [];
          for (let i = 0; i < raw.length; i++) {
            if (this.isRepoBlocked(raw[i], blocked)) {
              hiddenAdded++;
            } else {
              filtered.push(raw[i]);
            }
          }
          this.results = filtered;
          visibleAdded = filtered.length;
          this.hiddenCount = hiddenAdded;
          this.source = page.source;
          this.totalCount = page.source === 'github' ? page.total : 0;
        } else {
          const merged: Repo[] = this.results.slice();
          for (let i = 0; i < raw.length; i++) {
            if (this.isRepoBlocked(raw[i], blocked)) {
              hiddenAdded++;
            } else {
              merged.push(raw[i]);
              visibleAdded++;
            }
          }
          this.results = merged;
          this.hiddenCount = this.hiddenCount + hiddenAdded;
          if (this.source === 'github' && page.total > this.totalCount) {
            this.totalCount = page.total;
          }
        }
        this.pageOffset = this.pageOffset + raw.length;
        this.totalShown = this.pageOffset;
        const rawFetched: number = this.results.length + this.hiddenCount;
        const hitPageLimit: boolean = this.totalCount > 0 && rawFetched >= this.totalCount;
        const hitApiCap: boolean = rawFetched >= 1000;
        this.endReached = raw.length < 20 || hitPageLimit || hitApiCap;
        rounds++;
        if (visibleAdded >= 8 || this.endReached || blocked.length === 0) {
          break;
        }
      }
      this.searched = true;
      this.errorMsg = '';
    } catch (e) {
      const err = e as Error;
      this.errorMsg = err.message === undefined ? '搜索失败' : err.message;
    }
    this.loading = false;
  }

  /** 下拉刷新当前排序下的搜索结果 */
  private async doRefresh(): Promise<void> {
    if (this.loading || this.query.trim() === '') {
      this.refreshing = false;
      return;
    }
    await this.doSearch(true);
    this.refreshing = false;
  }

  @Builder
  RefreshHeader() {
    Row() {
      LoadingProgress()
        .width(18)
        .height(18)
        .color($r('app.color.accent'))
      Text('正在刷新搜索结果…')
        .fontSize(12)
        .fontColor($r('app.color.text_dim'))
        .margin({ left: 8 })
    }
    .width('100%')
    .height(44)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
  }

  private resultSummary(): string {
    const hiddenSuffix: string = this.hiddenCount > 0 ? '（已屏蔽 ' + this.hiddenCount.toString() + ' 个）' : '';
    if (this.totalCount > this.results.length + this.hiddenCount) {
      return 'GitHub 共找到 ' + formatCount(this.totalCount) + ' 个仓库，已加载 ' + this.results.length.toString() + ' 个' + hiddenSuffix;
    }
    if (this.source === 'github' && this.totalCount > 0) {
      return 'GitHub 共找到 ' + formatCount(this.totalCount) + ' 个仓库，已全部加载' + hiddenSuffix;
    }
    return '共加载 ' + this.results.length.toString() + ' 个仓库' + hiddenSuffix;
  }

  build() {
    Column() {
      Row() {
        Column() {
          Row() {
            Text('搜索')
              .fontSize(24)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text'))
            Text('GitHub')
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.accent'))
              .backgroundColor($r('app.color.selected_bg'))
              .padding({ left: 8, right: 8, top: 3, bottom: 3 })
              .borderRadius(10)
              .margin({ left: 8 })
          }
          .alignItems(VerticalAlign.Center)
          Text('发现并下载 GitHub 上的开源项目')
            .fontSize(12)
            .fontColor($r('app.color.text_dim'))
            .margin({ top: 2 })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 10, bottom: 10 })

      Row() {
        Stack({ alignContent: Alignment.End }) {
          TextInput({ placeholder: '输入关键词搜索 GitHub 仓库', text: this.query })
            .id('searchInput')
            .placeholderColor($r('app.color.text_dim'))
            .fontColor($r('app.color.text'))
            .fontSize(15)
            .backgroundColor($r('app.color.card'))
            .height(44)
            .width('100%')
            .borderRadius(14)
            .border({ width: 1, color: $r('app.color.border') })
            .padding({ left: 14, right: this.query !== '' ? 40 : 14 })
            .enterKeyType(EnterKeyType.Search)
            .onChange((value: string) => {
              this.query = value;
            })
            .onSubmit((enterKey: EnterKeyType) => {
              this.hideKeyboard();
              this.doSearch(true);
            })
          if (this.query !== '') {
            Text('✕')
              .fontSize(15)
              .fontColor($r('app.color.text_dim'))
              .padding({ left: 10, right: 12, top: 8, bottom: 8 })
              .margin({ right: 2 })
              .onClick(() => {
                // 清空搜索框并立刻聚焦输入框，直接弹出手机键盘
                this.query = '';
                this.errorMsg = '';
                setTimeout(() => {
                  try {
                    focusControl.requestFocus('searchInput');
                  } catch (e) {
                    // 忽略聚焦异常
                  }
                }, 60);
              })
          }
        }
        .height(44)
        .layoutWeight(1)
        Button('搜索')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.on_accent'))
          .backgroundColor($r('app.color.accent'))
          .height(44)
          .borderRadius(14)
          .margin({ left: 8 })
          .onClick(() => {
            this.hideKeyboard();
            this.doSearch(true);
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16 })

      // 排序方式
      Scroll() {
        Row() {
          Text('排序')
            .fontSize(12)
            .fontColor($r('app.color.text_dim'))
            .margin({ right: 6 })
          ForEach(SORT_OPTIONS, (opt: SortOption) => {
            Text(opt.label)
              .fontSize(13)
              .fontColor(this.sort === opt.key ? $r('app.color.on_accent') : $r('app.color.text'))
              .backgroundColor(this.sort === opt.key ? $r('app.color.accent') : $r('app.color.card'))
              .border({ width: 1, color: this.sort === opt.key ? $r('app.color.accent') : $r('app.color.border') })
              .padding({ left: 12, right: 12, top: 6, bottom: 6 })
              .borderRadius(14)
              .margin({ right: 8 })
              .animation({ duration: 160, curve: Curve.EaseOut })
              .onClick(() => {
                if (this.sort !== opt.key) {
                  this.sort = opt.key;
                  if (this.query.trim() !== '') {
                    this.doSearch(true);
                  }
                }
              })
          }, (opt: SortOption) => opt.key)
        }
        .padding({ left: 16, right: 16, top: 10, bottom: 2 })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')

      if (this.errorMsg !== '') {
        Text(this.errorMsg)
          .fontSize(13)
          .fontColor($r('app.color.bad'))
          .width('100%')
          .padding({ left: 16, right: 16, top: 10 })
      }

      if (this.loading && this.results.length === 0) {
        Column() {
          LoadingProgress()
            .width(40)
            .height(40)
            .color($r('app.color.accent'))
          Text('正在搜索…')
            .fontSize(13)
            .fontColor($r('app.color.text_dim'))
            .margin({ top: 8 })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else if (this.searched && !this.loading && this.results.length === 0 && this.errorMsg === '') {
        Column() {
          if (this.hiddenCount > 0) {
            Text('结果已全部屏蔽')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text'))
            Text('搜索到的 ' + this.hiddenCount.toString() + ' 个仓库都命中了屏蔽关键词')
              .fontSize(12)
              .fontColor($r('app.color.text_dim'))
              .margin({ top: 6 })
            Button('到设置调整屏蔽关键词')
              .fontSize(13)
              .fontColor($r('app.color.accent'))
              .backgroundColor($r('app.color.card_light'))
              .height(36)
              .borderRadius(18)
              .margin({ top: 12 })
              .onClick(() => {
                this.onOpenSettings();
              })
          } else {
            Text('没有找到相关仓库')
              .fontSize(15)
              .fontColor($r('app.color.text_dim'))
            Text('换个关键词试试')
              .fontSize(12)
              .fontColor($r('app.color.text_dim'))
              .margin({ top: 6 })
          }
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else if (this.results.length > 0) {
        Text(this.resultSummary())
          .fontSize(12)
          .fontColor($r('app.color.text_dim'))
          .width('100%')
          .padding({ left: 18, right: 16, top: 8, bottom: 2 })

        Refresh({ refreshing: $$this.refreshing, builder: this.RefreshHeader() }) {
          List({ space: 12 }) {
            ForEach(this.results, (item: Repo, index: number) => {
              ListItem() {
                RepoCard({
                  repo: item,
                  onOpen: (r: Repo) => {
                    this.onOpen(r);
                  }
                })
              }
            }, (item: Repo, index: number) => item.fullName + '_' + index.toString())

            ListItem() {
              Column() {
                if (this.loading) {
                  LoadingProgress()
                    .width(20)
                    .height(20)
                    .color($r('app.color.accent'))
                } else if (!this.endReached) {
                  Button('加载更多')
                    .fontSize(13)
                    .fontColor($r('app.color.accent'))
                    .backgroundColor($r('app.color.card_light'))
                    .height(36)
                    .borderRadius(18)
                    .onClick(() => {
                      this.doSearch(false);
                    })
                } else {
                  Text('— 没有更多结果了 —')
                    .fontSize(12)
                    .fontColor($r('app.color.text_dim'))
                }
              }
              .width('100%')
              .height(50)
              .justifyContent(FlexAlign.Center)
            }
          }
          .width('100%')
          .height('100%')
          .padding({ left: 12, right: 12, top: 8, bottom: 4 })
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          .onReachEnd(() => {
            if (!this.endReached && !this.loading && this.results.length > 0) {
              this.doSearch(false);
            }
          })
        }
        .layoutWeight(1)
        .width('100%')
        .onRefreshing(() => {
          this.doRefresh();
        })
      } else {
        Blank().layoutWeight(1)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.surface'))
  }
}
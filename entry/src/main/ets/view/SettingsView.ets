import {
  MirrorDef,
  MirrorHealth,
  Settings,
  cloneSettings,
  defaultSettings
} from '../model/Models';
import {
  MirrorTester
} from '../service/Mirrors';
import {
  formatSize
} from '../model/Models';

interface ThemeOption {
  key: string;
  label: string;
}

const THEME_OPTIONS: ThemeOption[] = [
  { key: 'system', label: '跟随系统' },
  { key: 'light', label: '浅色' },
  { key: 'dark', label: '深色' }
];

/** 设置页：外观主题、镜像加速开关、线路选择、测速与自定义代理 */
@Component
export struct SettingsView {
  @Prop settings: Settings = defaultSettings();
  @Prop health: MirrorHealth[] = [];
  @Prop testing: boolean = false;
  @Prop githubLogin: string = '';
  @Prop githubName: string = '';
  @Prop mirrorFeedCount: number = 0;
  @Prop mirrorFeedUpdated: string = '';
  @Prop mirrorFeedRefreshing: boolean = false;
  onChange: (s: Settings) => void = () => {
  };
  onTest: () => void = () => {
  };
  onReset: () => void = () => {
  };
  onToast: (msg: string) => void = () => {
  };
  onGithubLogin: () => void = () => {
  };
  onGithubLogout: () => void = () => {
  };
  onRefreshMirrors: () => void = () => {
  };
  onOpenPrivacy: () => void = () => {
  };
  onOpenLicenses: () => void = () => {
  };
  onWithdrawConsent: () => void = () => {
  };
  onClearData: () => void = () => {
  };
  @State customText: string = '';
  @State blockedText: string = '';
  @State confirmClear: boolean = false;

  aboutToAppear(): void {
    this.customText = this.settings.customProxies;
    this.blockedText = this.settings.blockedKeywords === undefined ? '' : this.settings.blockedKeywords;
  }

  private countBlocked(text: string): number {
    if (text === undefined || text === '') {
      return 0;
    }
    const parts: string[] = text.split(/[\r\n,，;；]+/);
    const out: string[] = [];
    for (let i = 0; i < parts.length; i++) {
      const k: string = parts[i].trim().toLowerCase();
      if (k !== '' && out.indexOf(k) < 0) {
        out.push(k);
      }
    }
    return out.length;
  }

  private mirrors(): MirrorDef[] {
    return MirrorTester.allMirrors(this.settings);
  }

  private healthOf(id: string): MirrorHealth | undefined {
    for (let i = 0; i < this.health.length; i++) {
      if (this.health[i].id === id) {
        return this.health[i];
      }
    }
    return undefined;
  }

  private statusLabel(m: MirrorDef): string {
    const h: MirrorHealth | undefined = this.healthOf(m.id);
    if (h === undefined) {
      return this.testing ? '测速中…' : '未测速';
    }
    if (h.ok) {
      let s: string = '可用 · ' + h.latency.toString() + ' ms';
      if (h.speed > 0) {
        s += ' · 约 ' + formatSize(h.speed) + '/s';
      }
      return s;
    }
    return '不可用';
  }

  private statusColor(m: MirrorDef): ResourceColor {
    const h: MirrorHealth | undefined = this.healthOf(m.id);
    if (h === undefined) {
      return $r('app.color.text_dim');
    }
    return h.ok ? $r('app.color.ok') : $r('app.color.bad');
  }

  private isSelected(m: MirrorDef): boolean {
    return !this.settings.autoMode && this.settings.selectedMirrorId === m.id;
  }

  private directStatus(): string {
    const h: MirrorHealth | undefined = this.healthOf('direct');
    if (h === undefined) {
      return 'GitHub 连通性：未检测';
    }
    return h.ok ? 'GitHub 直连：可以访问（' + h.latency.toString() + ' ms）' : 'GitHub 直连：无法访问，将自动使用镜像';
  }

  build() {
    Scroll() {
      Column() {
        Column() {
          Text('设置')
            .fontSize(24)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text'))
          Text('外观、账号与下载镜像偏好')
            .fontSize(12)
            .fontColor($r('app.color.text_dim'))
            .margin({ top: 2 })
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .padding({ top: 10, bottom: 10 })

        // ===== 外观主题 =====
        Column() {
          Text('外观')
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text'))
            .width('100%')
          Text('选择浅色、深色，或跟随手机系统外观；切换后即时生效')
            .fontSize(12)
            .fontColor($r('app.color.text_dim'))
            .margin({ top: 3 })
            .width('100%')
            .lineHeight(17)
          Row() {
            ForEach(THEME_OPTIONS, (opt: ThemeOption) => {
              Button(opt.label)
                .fontSize(13)
                .fontWeight(this.settings.themeMode === opt.key ? FontWeight.Medium : FontWeight.Regular)
                .fontColor(this.settings.themeMode === opt.key ? $r('app.color.on_accent') : $r('app.color.text'))
                .backgroundColor(this.settings.themeMode === opt.key ? $r('app.color.accent') : $r('app.color.card_light'))
                .height(38)
                .layoutWeight(1)
                .borderRadius(12)
                .margin({ left: opt.key === 'system' ? 0 : 8 })
                .stateEffect(true)
                .onClick(() => {
                  if (this.settings.themeMode !== opt.key) {
                    const s: Settings = cloneSettings(this.settings);
                    s.themeMode = opt.key;
                    this.onChange(s);
                  }
                })
            }, (opt: ThemeOption) => opt.key)
          }
          .width('100%')
          .margin({ top: 12 })
        }
        .width('100%')
        .padding(16)
        .backgroundColor($r('app.color.card'))
        .borderRadius(18)
        .border({ width: 1, color: $r('app.color.border') })
        .alignItems(HorizontalAlign.Start)
        .margin({ bottom: 14 })

        // ===== GitHub 账号 =====
        Column() {
          Row() {
            Column() {
              Text('GitHub 账号')
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text'))
              if (this.githubLogin !== '') {
                Text('已登录：@' + this.githubLogin + (this.githubName !== '' ? '（' + this.githubName + '）' : ''))
                  .fontSize(13)
                  .fontColor($r('app.color.ok'))
                  .margin({ top: 3 })
                Text('可以在仓库详情页点 Star、Fork、Watch 订阅，也可以在底栏「我的」页面查看 Star / Fork 过的仓库；登录令牌仅保存在本机。')
                  .fontSize(12)
                  .fontColor($r('app.color.text_dim'))
                  .margin({ top: 3 })
                  .lineHeight(17)
              } else {
                Text('未登录。使用 GitHub 网页登录（不需要填写 Token），登录后可在「我的」查看 Star / Fork 仓库，并提高搜索接口请求限额。')
                  .fontSize(12)
                  .fontColor($r('app.color.text_dim'))
                  .margin({ top: 3 })
                  .lineHeight(17)
              }
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
          }
          .width('100%')

          if (this.githubLogin === '') {
            Button('GitHub 网页登录')
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.on_accent'))
              .backgroundColor($r('app.color.accent'))
              .height(40)
              .borderRadius(20)
              .width('100%')
              .margin({ top: 12 })
              .onClick(() => {
                this.onGithubLogin();
              })
          } else {
            Button('退出 GitHub 登录')
              .fontSize(14)
              .fontColor($r('app.color.text'))
              .backgroundColor($r('app.color.card_light'))
              .height(40)
              .borderRadius(20)
              .width('100%')
              .margin({ top: 12 })
              .onClick(() => {
                this.onGithubLogout();
              })
          }
        }
        .width('100%')
        .padding(16)
        .backgroundColor($r('app.color.card'))
        .borderRadius(18)
        .border({ width: 1, color: $r('app.color.border') })
        .alignItems(HorizontalAlign.Start)
        .margin({ bottom: 14 })

        // ===== 搜索屏蔽关键词 =====
        Column() {
          Text('搜索屏蔽关键词')
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text'))
            .width('100%')
          Text('搜索结果里的仓库名、作者、描述或标签包含以下关键词时自动隐藏，不显示在搜索列表中。每行一个，也支持用中文/英文逗号或分号分隔；留空则不过滤。')
            .fontSize(12)
            .fontColor($r('app.color.text_dim'))
            .margin({ top: 3 })
            .width('100%')
            .lineHeight(17)
          TextArea({
            placeholder: '每行一个屏蔽关键词',
            text: this.blockedText
          })
            .placeholderColor($r('app.color.text_dim'))
            .fontColor($r('app.color.text'))
            .fontSize(13)
            .backgroundColor($r('app.color.card_light'))
            .width('100%')
            .height(88)
            .borderRadius(14)
            .margin({ top: 10 })
            .onChange((value: string) => {
              this.blockedText = value;
            })
          Text('当前已填写 ' + this.countBlocked(this.blockedText).toString() + ' 个屏蔽关键词')
            .fontSize(11)
            .fontColor($r('app.color.text_dim'))
            .width('100%')
            .margin({ top: 6 })
          Row() {
            Button('保存屏蔽关键词')
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.on_accent'))
              .backgroundColor($r('app.color.accent'))
              .height(40)
              .borderRadius(20)
              .layoutWeight(1)
              .onClick(() => {
                const s: Settings = cloneSettings(this.settings);
                s.blockedKeywords = this.blockedText;
                this.onChange(s);
                this.onToast('已保存 ' + this.countBlocked(this.blockedText).toString() + ' 个屏蔽关键词，搜索将立即生效');
              })
            Button('清空')
              .fontSize(14)
              .fontColor($r('app.color.text'))
              .backgroundColor($r('app.color.card_light'))
              .height(40)
              .borderRadius(20)
              .margin({ left: 10 })
              .onClick(() => {
                this.blockedText = '';
                const s: Settings = cloneSettings(this.settings);
                s.blockedKeywords = '';
                this.onChange(s);
                this.onToast('已清空屏蔽关键词，搜索不再过滤');
              })
          }
          .width('100%')
          .margin({ top: 10 })
        }
        .width('100%')
        .padding(16)
        .backgroundColor($r('app.color.card'))
        .borderRadius(18)
        .border({ width: 1, color: $r('app.color.border') })
        .alignItems(HorizontalAlign.Start)
        .margin({ bottom: 14 })

        // ===== 镜像加速 =====
        Column() {
          Row() {
            Column() {
              Text('下载镜像加速')
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text'))
              Text('下载 GitHub 资源时通过镜像线路加速；启动时自动测速，下载前可查看延时并选线')
                .fontSize(12)
                .fontColor($r('app.color.text_dim'))
                .margin({ top: 3 })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)

            Toggle({ type: ToggleType.Switch, isOn: this.settings.mirrorEnabled })
              .selectedColor($r('app.color.accent'))
              .onChange((isOn: boolean) => {
                if (isOn !== this.settings.mirrorEnabled) {
                  const s: Settings = cloneSettings(this.settings);
                  s.mirrorEnabled = isOn;
                  this.onChange(s);
                }
              })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Divider()
            .color($r('app.color.card_light'))
            .margin({ top: 14, bottom: 14 })

          Row() {
            Column() {
              Text('自动选线模式')
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.settings.mirrorEnabled ? $r('app.color.text') : $r('app.color.text_dim'))
              Text('开启：按启动测速结果自动选最快可用线路，失败自动换下一条并续传；关闭：严格只用你手动指定的线路，绝不自动换线。在下载选线面板手动选某条线路会自动关闭此开关；在选线面板选「自动选择线路」会重新开启。')
                .fontSize(12)
                .fontColor($r('app.color.text_dim'))
                .margin({ top: 3 })
                .lineHeight(17)
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)

            Toggle({ type: ToggleType.Switch, isOn: this.settings.autoMode })
              .selectedColor($r('app.color.accent'))
              .enabled(this.settings.mirrorEnabled)
              .onChange((isOn: boolean) => {
                if (isOn !== this.settings.autoMode) {
                  const s: Settings = cloneSettings(this.settings);
                  s.autoMode = isOn;
                  this.onChange(s);
                }
              })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .padding(16)
        .backgroundColor($r('app.color.card'))
        .borderRadius(18)
        .border({ width: 1, color: $r('app.color.border') })

        // ===== 线路列表 =====
        Row() {
          Text(this.settings.autoMode ? '线路测速排名' : '选择下载线路（点一下设为指定线路）')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text'))
            .layoutWeight(1)
        }
        .width('100%')
        .margin({ top: 18, bottom: 8 })

        Text(this.directStatus())
          .fontSize(12)
          .fontColor($r('app.color.text_dim'))
          .width('100%')
          .margin({ bottom: 8 })

        Column() {
          ForEach(this.mirrors(), (m: MirrorDef, index: number) => {
            Column() {
              Row() {
                Column() {
                  Row() {
                    Text(m.name)
                      .fontSize(15)
                      .fontWeight(FontWeight.Medium)
                      .fontColor($r('app.color.text'))
                    if (m.id === 'direct') {
                      Text('官方')
                        .fontSize(10)
                        .fontColor($r('app.color.accent'))
                        .backgroundColor($r('app.color.selected_bg'))
                        .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                        .borderRadius(8)
                        .margin({ left: 6 })
                    }
                    if (this.isSelected(m)) {
                      Text('当前指定')
                        .fontSize(10)
                        .fontColor($r('app.color.on_accent'))
                        .backgroundColor($r('app.color.accent'))
                        .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                        .borderRadius(8)
                        .margin({ left: 6 })
                    }
                  }
                  .alignItems(VerticalAlign.Center)

                  Text(m.note)
                    .fontSize(11)
                    .fontColor($r('app.color.text_dim'))
                    .margin({ top: 3 })
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                Text(this.statusLabel(m))
                  .fontSize(12)
                  .fontColor(this.statusColor(m))
                  .margin({ left: 8 })
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)

              if (m.template !== '') {
                Text(m.template)
                  .fontSize(10)
                  .fontColor($r('app.color.text_dim'))
                  .width('100%')
                  .margin({ top: 4 })
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
            }
            .width('100%')
            .padding(12)
            .margin({ bottom: 8 })
            .backgroundColor(this.isSelected(m) ? $r('app.color.selected_bg') : $r('app.color.card'))
            .borderRadius(14)
            .border({
              width: this.isSelected(m) ? 1 : 0,
              color: this.isSelected(m) ? $r('app.color.accent') : Color.Transparent
            })
            .opacity(this.settings.mirrorEnabled ? 1 : 0.5)
            .onClick(() => {
              if (!this.settings.mirrorEnabled) {
                this.onToast('请先开启下载镜像加速');
                return;
              }
              if (this.isSelected(m)) {
                return;
              }
              const s: Settings = cloneSettings(this.settings);
              s.autoMode = false;
              s.selectedMirrorId = m.id;
              this.onChange(s);
              this.onToast('已指定线路：' + m.name + '（下载时严格使用这条线路，不会自动换线）');
            })
          }, (m: MirrorDef, index: number) => m.id + '_' + this.settings.autoMode.toString() + '_' +
            this.settings.selectedMirrorId + '_' + this.statusLabel(m))
        }
        .width('100%')

        Button(this.testing ? '正在测速…' : '立即测速全部线路')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.on_accent'))
          .backgroundColor($r('app.color.accent'))
          .height(44)
          .width('100%')
          .borderRadius(22)
          .enabled(!this.testing)
          .margin({ top: 4 })
          .onClick(() => {
            this.onTest();
          })

        Text('测速只会在内存里读取测速样本的开头片段（约 15 KB），耗时几秒，不会在手机里留下任何文件。启动时会自动测速一次，结果直接显示在下载选线面板；自动选线模式也按此排名选线。')
          .fontSize(11)
          .fontColor($r('app.color.text_dim'))
          .width('100%')
          .margin({ top: 8 })
          .lineHeight(16)

        // ===== 自定义代理 =====
        Text('自定义代理线路')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text'))
          .width('100%')
          .margin({ top: 20, bottom: 8 })

        TextArea({
          placeholder: '每行一个代理地址，支持占位符：\nhttps://你的代理.com/{url}\nhttps://你的镜像.com/{ghpath}',
          text: this.customText
        })
          .placeholderColor($r('app.color.text_dim'))
          .fontColor($r('app.color.text'))
          .fontSize(13)
          .backgroundColor($r('app.color.card'))
          .width('100%')
          .height(120)
          .borderRadius(14)
          .onChange((value: string) => {
            this.customText = value;
          })

        Text('{url} 会被替换成完整的 GitHub 下载地址；{ghpath} 会被替换成去掉 https://github.com/ 之后的路径。以 # 开头的行会被忽略。')
          .fontSize(11)
          .fontColor($r('app.color.text_dim'))
          .width('100%')
          .margin({ top: 6 })
          .lineHeight(16)

        Row() {
          Button('保存自定义代理')
            .fontSize(14)
            .fontColor($r('app.color.on_accent'))
            .backgroundColor($r('app.color.accent'))
            .height(40)
            .borderRadius(20)
            .layoutWeight(1)
            .onClick(() => {
              const s: Settings = cloneSettings(this.settings);
              s.customProxies = this.customText;
              this.onChange(s);
              this.onToast('自定义代理已保存，将参与下次测速与下载');
            })
          Button('恢复默认设置')
            .fontSize(14)
            .fontColor($r('app.color.text'))
            .backgroundColor($r('app.color.card_light'))
            .height(40)
            .borderRadius(20)
            .margin({ left: 10 })
            .onClick(() => {
              this.customText = defaultSettings().customProxies;
              this.onReset();
            })
        }
        .width('100%')
        .margin({ top: 12 })

        // ===== 在线线路订阅 =====
        Column() {
          Text('在线线路订阅')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text'))
            .width('100%')
          Text(this.mirrorFeedCount > 0
            ? '已加载 ' + this.mirrorFeedCount.toString() + ' 条在线线路' + (this.mirrorFeedUpdated !== '' ? ' · 更新于 ' + this.mirrorFeedUpdated : '')
            : '尚未同步在线线路（当前仅使用内置线路与自定义代理）')
            .fontSize(13)
            .fontColor(this.mirrorFeedCount > 0 ? $r('app.color.ok') : $r('app.color.text_dim'))
            .width('100%')
            .margin({ top: 6 })
          Text('代理线路用久了容易失效。软件会定期从 GitHub 仓库里的 mirrors.json 拉取最新可用线路，并自动合并进下载线路列表；以后换线路只需更新 mirrors.json，不用重装软件。')
            .fontSize(11)
            .fontColor($r('app.color.text_dim'))
            .width('100%')
            .lineHeight(16)
            .margin({ top: 4 })
          Button(this.mirrorFeedRefreshing ? '正在更新在线线路…' : '从网络更新线路')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.on_accent'))
            .backgroundColor($r('app.color.accent'))
            .height(40)
            .width('100%')
            .borderRadius(20)
            .enabled(!this.mirrorFeedRefreshing)
            .margin({ top: 10 })
            .onClick(() => {
              this.onRefreshMirrors();
            })
        }
        .width('100%')
        .padding(16)
        .backgroundColor($r('app.color.card'))
        .borderRadius(18)
        .border({ width: 1, color: $r('app.color.border') })
        .alignItems(HorizontalAlign.Start)
        .margin({ top: 18 })

        // ===== 隐私与合规 =====
        Column() {
          Text('隐私与合规')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text'))
            .width('100%')
          Text('本应用无需注册即可使用，不集成广告或统计 SDK。登录令牌、设置、下载记录与下载文件仅保存在本机应用沙箱。')
            .fontSize(12)
            .fontColor($r('app.color.text_dim'))
            .width('100%')
            .lineHeight(17)
            .margin({ top: 6 })

          Row() {
            Button('查看隐私政策')
              .fontSize(13)
              .fontColor($r('app.color.text'))
              .backgroundColor($r('app.color.card_light'))
              .height(38)
              .borderRadius(19)
              .layoutWeight(1)
              .onClick(() => {
                this.onOpenPrivacy();
              })
            Button('查看开源许可')
              .fontSize(13)
              .fontColor($r('app.color.text'))
              .backgroundColor($r('app.color.card_light'))
              .height(38)
              .borderRadius(19)
              .layoutWeight(1)
              .margin({ left: 10 })
              .onClick(() => {
                this.onOpenLicenses();
              })
          }
          .width('100%')
          .margin({ top: 12 })

          if (!this.confirmClear) {
            Button('清除本机全部数据')
              .fontSize(13)
              .fontColor($r('app.color.text'))
              .backgroundColor($r('app.color.card_light'))
              .height(38)
              .borderRadius(19)
              .width('100%')
              .margin({ top: 10 })
              .onClick(() => {
                this.confirmClear = true;
              })
          } else {
            Column() {
              Text('将删除本机下载的文件、下载记录、GitHub 登录状态、设置与线路缓存，且无法恢复。')
                .fontSize(12)
                .fontColor($r('app.color.bad'))
                .width('100%')
                .lineHeight(17)
              Row() {
                Button('确认清除')
                  .fontSize(13)
                  .fontColor('#FFFFFF')
                  .backgroundColor($r('app.color.bad'))
                  .height(38)
                  .borderRadius(19)
                  .layoutWeight(1)
                  .onClick(() => {
                    this.confirmClear = false;
                    this.onClearData();
                  })
                Button('取消')
                  .fontSize(13)
                  .fontColor($r('app.color.text'))
                  .backgroundColor($r('app.color.card_light'))
                  .height(38)
                  .borderRadius(19)
                  .layoutWeight(1)
                  .margin({ left: 10 })
                  .onClick(() => {
                    this.confirmClear = false;
                  })
              }
              .width('100%')
              .margin({ top: 8 })
            }
            .width('100%')
            .margin({ top: 10 })
          }

          Button('撤回隐私同意并退出')
            .fontSize(13)
            .fontColor($r('app.color.bad'))
            .backgroundColor($r('app.color.card_light'))
            .height(38)
            .borderRadius(19)
            .width('100%')
            .margin({ top: 10 })
            .onClick(() => {
              this.onWithdrawConsent();
            })

          Text('撤回同意后应用将退出，下次启动会重新展示隐私提示，且在同意前不会上传任何信息。')
            .fontSize(11)
            .fontColor($r('app.color.text_dim'))
            .width('100%')
            .lineHeight(16)
            .margin({ top: 6 })
        }
        .width('100%')
        .padding(16)
        .backgroundColor($r('app.color.card'))
        .borderRadius(18)
        .border({ width: 1, color: $r('app.color.border') })
        .alignItems(HorizontalAlign.Start)
        .margin({ top: 18 })

        // ===== 关于 =====
        Column() {
          Text('关于')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text'))
            .width('100%')
          Text('Komi 下载（Komi Store 鸿蒙版）1.4.7')
            .fontSize(12)
            .fontColor($r('app.color.text_dim'))
            .margin({ top: 6 })
          Text('基于开源项目 Komi Store（Apache-2.0）移植的 HarmonyOS 7 原生版本，仅提供 GitHub 资源搜索与文件下载，不提供应用安装或应用分发服务；Release 资源列表与 README 来自 Komi 开源公开只读后端 api.github-store.org。')
            .fontSize(12)
            .fontColor($r('app.color.text_dim'))
            .margin({ top: 4 })
            .lineHeight(18)
        }
        .width('100%')
        .padding(16)
        .backgroundColor($r('app.color.card'))
        .borderRadius(18)
        .border({ width: 1, color: $r('app.color.border') })
        .alignItems(HorizontalAlign.Start)
        .margin({ top: 14, bottom: 20 })
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.surface'))
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }
}
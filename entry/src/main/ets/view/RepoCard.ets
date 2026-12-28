import {
  Repo,
  emptyRepo,
  formatCount,
  timeAgo
} from '../model/Models';

/** 仓库卡片（发现页与搜索页共用） */
@Component
export struct RepoCard {
  @Prop repo: Repo = emptyRepo();
  onOpen: (repo: Repo) => void = () => {
  };
  @State avatarOk: boolean = true;
  @State pressed: boolean = false;

  private avatarColor(login: string): string {
    const colors: string[] = ['#2F6F8F', '#5B4B8A', '#8A5B3F', '#3F7F5B', '#7A3F5B', '#4F6B8A'];
    let sum: number = 0;
    for (let i = 0; i < login.length; i++) {
      sum += login.charCodeAt(i);
    }
    return colors[sum % colors.length];
  }

  build() {
    Column() {
      Row() {
        Stack() {
          Text(this.repo.ownerLogin.length > 0 ? this.repo.ownerLogin.substring(0, 1).toUpperCase() : '?')
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
          if (this.avatarOk && this.repo.ownerLogin !== '') {
            Image('https://github.com/' + this.repo.ownerLogin + '.png?size=96')
              .width(34)
              .height(34)
              .borderRadius(17)
              .objectFit(ImageFit.Cover)
              .onError(() => {
                this.avatarOk = false;
              })
          }
        }
        .width(34)
        .height(34)
        .borderRadius(17)
        .backgroundColor(this.avatarColor(this.repo.ownerLogin))

        Text(this.repo.ownerLogin + ' / ' + this.repo.name)
          .fontSize(13)
          .fontColor($r('app.color.text_dim'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ left: 10 })
          .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(this.repo.name)
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text'))
        .width('100%')
        .margin({ top: 8 })

      if (this.repo.description !== '') {
        Text(this.repo.description)
          .fontSize(14)
          .fontColor($r('app.color.text_dim'))
          .lineHeight(20)
          .maxLines(3)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .margin({ top: 6 })
      }

      Row() {
        Text('★ ' + formatCount(this.repo.stars))
          .fontSize(13)
          .fontColor($r('app.color.text_dim'))
        Text('⑂ ' + formatCount(this.repo.forks))
          .fontSize(13)
          .fontColor($r('app.color.text_dim'))
          .margin({ left: 14 })
        if (this.repo.language !== '') {
          Text('● ' + this.repo.language)
            .fontSize(13)
            .fontColor($r('app.color.text_dim'))
            .margin({ left: 14 })
            .maxLines(1)
        }
      }
      .width('100%')
      .margin({ top: 10 })

      Row() {
        if (this.repo.latestReleaseTag !== '') {
          Text(this.repo.latestReleaseTag)
            .fontSize(11)
            .fontColor($r('app.color.accent'))
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .borderRadius(10)
            .backgroundColor($r('app.color.selected_bg'))
            .maxLines(1)
        }
        Text(timeAgo(this.repo.updatedAt !== '' ? this.repo.updatedAt : this.repo.latestReleaseDate))
          .fontSize(12)
          .fontColor($r('app.color.text_dim'))
          .margin({ left: 8 })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .margin({ top: 10 })

      Button('查看详情')
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.on_accent'))
        .backgroundColor($r('app.color.accent'))
        .height(40)
        .width('100%')
        .borderRadius(20)
        .margin({ top: 14 })
    }
    .width('100%')
    .padding(16)
    .backgroundColor($r('app.color.card'))
    .borderRadius(20)
    .border({ width: 1, color: $r('app.color.border') })
    .shadow({ radius: 16, color: '#18000000', offsetY: 4 })
    .scale({ x: this.pressed ? 0.98 : 1, y: this.pressed ? 0.98 : 1 })
    .animation({ duration: 150, curve: Curve.EaseOut })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.pressed = true;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressed = false;
      }
    })
    .onClick(() => {
      // 点击卡片任意位置（不只是「查看详情」按钮）都能进入仓库详情
      this.onOpen(this.repo);
    })
    .alignItems(HorizontalAlign.Start)
  }
}
import {
  webview
} from '@kit.ArkWeb';


/**
 * 本地文档查看页：隐私政策 / 开源许可（rawfile 离线 HTML，不联网）
 */
@Component
export struct DocView {
  @Prop kind: string = 'privacy';
  @Prop title: string = '隐私政策';
  @StorageProp('isDarkTheme') isDark: boolean = true;
  onClose: () => void = () => {
  };
  private privacyController: webview.WebviewController = new webview.WebviewController();
  private licensesController: webview.WebviewController = new webview.WebviewController();

  build() {
    Column() {
      Row() {
        Text('‹ 关闭')
          .fontSize(15)
          .fontColor($r('app.color.accent'))
          .padding({ left: 14, right: 12, top: 10, bottom: 10 })
          .onClick(() => {
            this.onClose();
          })
        Text(this.title)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text'))
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
        Text('本地文档')
          .fontSize(12)
          .fontColor($r('app.color.text_dim'))
          .padding({ left: 12, right: 14, top: 10, bottom: 10 })
      }
      .width('100%')
      .backgroundColor($r('app.color.card'))
      .alignItems(VerticalAlign.Center)

      if (this.kind === 'licenses') {
        Web({ src: $rawfile('licenses.html'), controller: this.licensesController })
          .width('100%')
          .layoutWeight(1)
          .backgroundColor($r('app.color.bg'))
          .darkMode(this.isDark ? WebDarkMode.On : WebDarkMode.Off)
          .javaScriptAccess(false)
          .domStorageAccess(false)
          .fileAccess(false)
          .geolocationAccess(false)
      } else {
        Web({ src: $rawfile('privacy.html'), controller: this.privacyController })
          .width('100%')
          .layoutWeight(1)
          .backgroundColor($r('app.color.bg'))
          .darkMode(this.isDark ? WebDarkMode.On : WebDarkMode.Off)
          .javaScriptAccess(false)
          .domStorageAccess(false)
          .fileAccess(false)
          .geolocationAccess(false)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.bg'))
  }
}
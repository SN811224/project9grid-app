import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  // Cover the whole window, including any sheet, before iOS takes a snapshot.
  private var privacyCover: UIView?

  override init() {
    super.init()
    let events = NotificationCenter.default
    events.addObserver(self, selector: #selector(hideContent(_:)),
                       name: UIScene.willDeactivateNotification, object: nil)
    events.addObserver(self, selector: #selector(restoreContent(_:)),
                       name: UIScene.didActivateNotification, object: nil)
  }

  @objc private func hideContent(_ notice: Notification) {
    guard let scene = notice.object as? UIWindowScene, scene == window?.windowScene else { return }
    if let window = self.window,
       privacyCover == nil {
      let cover = UIView(frame: window.bounds)
      cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      cover.backgroundColor = UIColor(red: 0.08, green: 0.24, blue: 0.38, alpha: 1)
      let mark = UIImageView(image: UIImage(systemName: "lock.fill"))
      mark.tintColor = .white
      mark.contentMode = .scaleAspectFit
      mark.frame.size = CGSize(width: 32, height: 40)
      mark.center = CGPoint(x: cover.bounds.midX, y: cover.bounds.midY)
      mark.autoresizingMask = [.flexibleLeftMargin, .flexibleRightMargin, .flexibleTopMargin, .flexibleBottomMargin]
      cover.addSubview(mark)
      window.addSubview(cover)
      privacyCover = cover
    }
  }

  @objc private func restoreContent(_ notice: Notification) {
    guard let scene = notice.object as? UIWindowScene, scene == window?.windowScene else { return }
    privacyCover?.removeFromSuperview()
    privacyCover = nil
  }
}

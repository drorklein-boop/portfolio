import UIKit
import UserNotifications

/// תזכורת ב־19:00 בערב שלפני כל יום צילום. נשמר רק בטלפון, בלי שרת.
struct Shoot {
    let id: String, name: String, place: String, date: String

    init?(_ d: [String: Any]) {
        guard let id = d["id"] as? String, !id.isEmpty,
              let date = d["date"] as? String, date.count == 10 else { return nil }
        self.id = id
        self.date = date
        name = d["name"] as? String ?? ""
        place = d["place"] as? String ?? ""
    }

    /// הערב שלפני, לפי שעון ישראל
    var remindAt: DateComponents? {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Jerusalem")!
        let p = date.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3,
              let day = cal.date(from: DateComponents(year: p[0], month: p[1], day: p[2], hour: 19)),
              let eve = cal.date(byAdding: .day, value: -1, to: day), eve > Date() else { return nil }
        var c = cal.dateComponents([.year, .month, .day, .hour, .minute], from: eve)
        c.timeZone = cal.timeZone
        return c
    }
}

final class Reminders {
    private let center = UNUserNotificationCenter.current()
    private let askedKey = "reminders.askedFor"   // ימי הצילום שכבר שאלנו עליהם
    private let countKey = "reminders.askCount"
    private let maxAsks = 3
    private var last: (shoots: [Shoot], english: Bool)?

    /// כשחוזרים לאפליקציה: בודקים שוב, למקרה שהשאלה התפספסה או שההתראות הופעלו בהגדרות
    func refresh(from vc: UIViewController) {
        if let l = last { sync(l.shoots, english: l.english, from: vc) }
    }

    func sync(_ shoots: [Shoot], english: Bool, from vc: UIViewController) {
        last = (shoots, english)
        let future = shoots.filter { $0.remindAt != nil }.sorted { $0.date < $1.date }
        center.getNotificationSettings { settings in
            DispatchQueue.main.async {
                #if DEBUG
                NSLog("SKYZOTEST sync future=%d status=%d asked=%d busy=%d", future.count, settings.authorizationStatus.rawValue,
                      self.asked.count, vc.presentedViewController == nil ? 0 : 1)
                #endif
                switch settings.authorizationStatus {
                case .authorized, .provisional, .ephemeral:
                    self.schedule(future, english: english)
                case .notDetermined where self.askCount < self.maxAsks && future.contains(where: { !self.asked.contains($0.id) }):
                    self.ask(future, english: english, from: vc)
                default:
                    break
                }
            }
        }
    }

    private var askCount: Int { UserDefaults.standard.integer(forKey: countKey) }
    private var asked: [String] { UserDefaults.standard.stringArray(forKey: askedKey) ?? [] }

    private func ask(_ shoots: [Shoot], english: Bool, from vc: UIViewController, tries: Int = 10) {
        // חלון אחר פתוח, למשל בחירת תאריך: מנסים שוב עוד רגע
        guard vc.presentedViewController == nil, vc.viewIfLoaded?.window != nil else {
            if tries > 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self.ask(shoots, english: english, from: vc, tries: tries - 1) }
            }
            return
        }
        guard shoots.contains(where: { !asked.contains($0.id) }) else { return }
        // מסמנים את כל הימים הקיימים, כדי לשאול שוב רק כשנוסף יום חדש
        UserDefaults.standard.set(Array(Set(asked + shoots.map { $0.id })), forKey: askedKey)
        UserDefaults.standard.set(askCount + 1, forKey: countKey)
        let a = UIAlertController(title: english ? "Remind you the evening before?" : "להזכיר לכם בערב לפני?",
                                  message: english ? "We'll send a reminder at 19:00 on the evening before each shooting day."
                                                   : "נשלח תזכורת ב־19:00 בערב שלפני כל יום צילום.",
                                  preferredStyle: .alert)
        a.addAction(UIAlertAction(title: english ? "Not now" : "לא עכשיו", style: .cancel))
        a.addAction(UIAlertAction(title: english ? "Yes, remind me" : "כן, להזכיר", style: .default) { _ in
            self.center.requestAuthorization(options: [.alert, .sound]) { ok, _ in
                if ok { DispatchQueue.main.async { self.schedule(shoots, english: english) } }
            }
        })
        vc.present(a, animated: true)
        #if DEBUG
        NSLog("SKYZOTEST reminder question shown")
        #endif
    }

    private func schedule(_ shoots: [Shoot], english: Bool) {
        center.removeAllPendingNotificationRequests()
        for s in shoots.prefix(60) {   // iOS שומר עד 64 תזכורות
            guard let when = s.remindAt else { continue }
            let c = UNMutableNotificationContent()
            c.title = english ? "Shooting day tomorrow" : "מחר יום צילום"
            let what = [s.name, s.place].filter { !$0.isEmpty }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
            c.body = (what + [english ? "Check wind and restrictions again before you fly."
                                      : "כדאי לבדוק שוב רוח והגבלות לפני שממריאים."]).joined(separator: "\n")
            c.sound = .default
            center.add(UNNotificationRequest(identifier: "shoot-" + s.id, content: c,
                                             trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
        }
    }
}

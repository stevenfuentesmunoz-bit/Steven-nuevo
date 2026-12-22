import UIKit
import WebKit
import UniformTypeIdentifiers

@main
class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let w = UIWindow(frame: UIScreen.main.bounds)
        w.rootViewController = WebVC()
        w.makeKeyAndVisible()
        window = w
        return true
    }
}

class WebVC: UIViewController, WKScriptMessageHandler, UIDocumentPickerDelegate {
    var modo: String = "open"
    var web: WKWebView!
    var buffer = Data()

    override func loadView() {
        let config = WKWebViewConfiguration()
        config.userContentController.add(self, name: "guardar")
        config.userContentController.add(self, name: "abrir")
        let w = WKWebView(frame: .zero, configuration: config)
        w.isOpaque = false
        w.backgroundColor = UIColor(red: 0.17, green: 0.17, blue: 0.19, alpha: 1)
        w.scrollView.bounces = false
        w.scrollView.contentInsetAdjustmentBehavior = .never
        web = w
        view = w
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        if let url = Bundle.main.url(forResource: "index", withExtension: "html") {
            web.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
    }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        return .all
    }

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        if message.name == "abrir" {
            abrirSelector(message.body)
        } else {
            recibirArchivo(message.body)
        }
    }

    // Selector nativo de Archivos (todas las carpetas)
    func abrirSelector(_ body: Any) {
        var m = "open"
        if let d = body as? [String: Any], let x = d["modo"] as? String { m = x }
        modo = m
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [UTType.item], asCopy: true)
        picker.allowsMultipleSelection = (m == "imp")
        picker.delegate = self
        present(picker, animated: true, completion: nil)
    }

    // Archivo que el HTML quiere guardar: llega por partes y se abre "Guardar en Archivos"
    func recibirArchivo(_ body: Any) {
        guard let d = body as? [String: Any] else { return }
        guard let name = d["name"] as? String else { return }
        guard let b64 = d["chunk"] as? String else { return }
        guard let i = d["i"] as? Int else { return }
        guard let last = d["last"] as? Bool else { return }
        guard let part = Data(base64Encoded: b64) else { return }
        if i == 0 { buffer = Data() }
        buffer.append(part)
        if !last { return }
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let url = docs.appendingPathComponent((name as NSString).lastPathComponent)
        do { try buffer.write(to: url) } catch { return }
        buffer = Data()
        let share = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        if let pop = share.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        }
        present(share, animated: true, completion: nil)
    }

    // Archivos elegidos: se pasan al HTML por partes de 1 MB
    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        var pasos: [String] = []
        var ids: [String] = []
        let size = 1_048_576
        var k = 0
        for url in urls {
            guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { continue }
            var nombre = url.lastPathComponent
            nombre = nombre.replacingOccurrences(of: "\\", with: "\\\\")
            nombre = nombre.replacingOccurrences(of: "'", with: "\\'")
            pasos.append("__ini(" + String(k) + ",'" + nombre + "')")
            var o = 0
            while o < data.count {
                let fin = min(o + size, data.count)
                let b64 = data.subdata(in: o..<fin).base64EncodedString()
                pasos.append("__parte(" + String(k) + ",'" + b64 + "')")
                o = fin
            }
            ids.append(String(k))
            k += 1
        }
        pasos.append("__listo('" + modo + "',[" + ids.joined(separator: ",") + "])")
        ejecutar(pasos, 0)
    }

    func ejecutar(_ pasos: [String], _ i: Int) {
        if i >= pasos.count { return }
        web.evaluateJavaScript(pasos[i]) { _, _ in
            self.ejecutar(pasos, i + 1)
        }
    }
}

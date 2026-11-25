/// A brand people get impersonated as, with the domains that really are theirs.
struct Brand: Sendable {
    let name: String
    /// The lowercase word that appears in lookalike domains, e.g. `itau`.
    let token: String
    /// Registrable domains owned by the brand.
    let officialDomains: Set<String>
    /// Global brands also run on many country domains (`google.fr`, `amazon.de`).
    var isGlobal = false

    init(_ name: String, _ token: String, _ domains: [String], global: Bool = false) {
        self.name = name
        self.token = token
        self.officialDomains = Set(domains)
        self.isGlobal = global
    }
}

enum Brands {
    static let all: [Brand] = brazilian + global

    static let brazilian: [Brand] = [
        Brand("Itaú", "itau", ["itau.com.br", "itau.com", "itauunibanco.com.br", "itau.com.ar", "itau.cl"]),
        Brand("Bradesco", "bradesco", ["bradesco.com.br", "banco.bradesco", "bradescoseguros.com.br"]),
        Brand("Nubank", "nubank", ["nubank.com.br", "nu.com.br", "nubank.com.mx"]),
        Brand("Santander", "santander", ["santander.com.br", "santander.com", "santander.co.uk", "santander.com.mx"]),
        Brand("Banco do Brasil", "bancodobrasil", ["bb.com.br", "bancodobrasil.com.br"]),
        Brand("Caixa Econômica", "caixaeconomica", ["caixa.gov.br"]),
        Brand("Inter", "bancointer", ["inter.co", "bancointer.com.br"]),
        Brand("PicPay", "picpay", ["picpay.com"]),
        Brand("PagBank", "pagseguro", ["pagseguro.uol.com.br", "pagseguro.com.br", "pagbank.com.br", "uol.com.br"]),
        Brand("Sicredi", "sicredi", ["sicredi.com.br"]),
        Brand("Sicoob", "sicoob", ["sicoob.com.br"]),
        Brand("Mercado Livre", "mercadolivre", ["mercadolivre.com.br", "mercadolivre.com", "mercadolibre.com"]),
        Brand("Mercado Pago", "mercadopago", ["mercadopago.com.br", "mercadopago.com", "mercadopago.com.ar"]),
        Brand("Magazine Luiza", "magazineluiza", ["magazineluiza.com.br", "magalu.com"]),
        Brand("Americanas", "americanas", ["americanas.com.br", "americanas.com"]),
        Brand("Casas Bahia", "casasbahia", ["casasbahia.com.br"]),
        Brand("Correios", "correios", ["correios.com.br", "correios.es"]),
        Brand("iFood", "ifood", ["ifood.com.br", "ifood.com"]),
    ]

    static let global: [Brand] = [
        Brand("Google", "google", ["google.com", "google-analytics.com", "googleapis.com", "googleusercontent.com", "googlesyndication.com", "googletagmanager.com", "googleadservices.com", "googlevideo.com"], global: true),
        Brand("Apple", "apple", ["apple.com", "icloud.com", "apple.news", "apple-dns.net", "cdn-apple.com", "apple-cloudkit.com", "mzstatic.com"], global: true),
        Brand("Microsoft", "microsoft", ["microsoft.com", "microsoftonline.com", "microsoft365.com"], global: true),
        Brand("Amazon", "amazon", ["amazon.com", "amazonaws.com", "amazon-adsystem.com", "amazon.com.br", "amazon.dev", "amazon.co.uk", "amazon.in", "amazon.jobs", "amazon.science", "amazonwebservices.com", "amazonvideo.com", "amazon.es"], global: true),
        Brand("Netflix", "netflix", ["netflix.com", "netflix.net"], global: true),
        Brand("PayPal", "paypal", ["paypal.com", "paypalobjects.com"], global: true),
        Brand("Facebook", "facebook", ["facebook.com", "facebook.net"], global: true),
        Brand("Instagram", "instagram", ["instagram.com"], global: true),
        Brand("WhatsApp", "whatsapp", ["whatsapp.com", "whatsapp.net"], global: true),
        Brand("LinkedIn", "linkedin", ["linkedin.com"], global: true),
        Brand("Spotify", "spotify", ["spotify.com", "scdn.co"], global: true),
        Brand("Dropbox", "dropbox", ["dropbox.com", "dropboxusercontent.com"], global: true),
        Brand("DocuSign", "docusign", ["docusign.com", "docusign.net"], global: true),
        Brand("Adobe", "adobe", ["adobe.com"], global: true),
        Brand("Binance", "binance", ["binance.com"], global: true),
        Brand("Coinbase", "coinbase", ["coinbase.com"], global: true),
        Brand("DHL", "dhl", ["dhl.com", "dhl.de"], global: true),
        Brand("FedEx", "fedex", ["fedex.com"], global: true),
        Brand("Chase", "chase", ["chase.com"], global: true),
        Brand("Wells Fargo", "wellsfargo", ["wellsfargo.com"], global: true),
        Brand("Bank of America", "bankofamerica", ["bankofamerica.com"], global: true),
        Brand("Steam", "steam", ["steampowered.com", "steamcommunity.com", "steamstatic.com"], global: true),
    ]
}

/// Domains where link shorteners live.
let linkShorteners: Set<String> = [
    "bit.ly", "tinyurl.com", "t.co", "goo.gl", "is.gd", "ow.ly", "buff.ly", "cutt.ly",
    "rebrand.ly", "shorturl.at", "tiny.cc", "rb.gy", "t.ly", "lnkd.in", "s.id",
]

/// TLDs that are cheap or free and heavily abused. They only add points.
let riskyTLDs: Set<String> = [
    "tk", "ml", "ga", "cf", "gq", "top", "xyz", "click", "icu", "buzz", "work", "support",
    "rest", "cam", "monster", "cyou", "sbs", "zip", "mov", "country", "kim", "loan",
]

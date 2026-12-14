"""
price_optimizer.py - Fiyat çekme stratejilerini test etme ve optimize etme
"""

import json
from tracker import get_product_price, _is_sane, _pick_best

# Test veri örnekleri farklı e-ticaret sitelerinden
TEST_URLS = {
    "trendyol": "https://www.trendyol.com/...",
    "hepsiburada": "https://www.hepsiburada.com/...",
    "amazon": "https://www.amazon.com.tr/...",
}

# Test stratejisi sonuçları (simüle)
SAMPLE_RESULTS = {
    "selector": 1299.99,           # CSS selector
    "json_ld": 1299.99,            # JSON-LD (structured data)
    "meta_tags": 1300.0,           # OG meta tags
    "microdata": 1299.99,          # Schema.org microdata
    "class_search": 1200.0,        # Class-based fallback (farklı)
    "general": 5000.0,             # Genel arama (hata)
}

def test_sanity_checks():
    """Sanity kontrolleri test et"""
    initial = 1500.0

    test_cases = [
        (1299.99, True, "Normal fiyat"),
        (150.0, True, "İndirimli fiyat"),
        (15000.0, True, "Yüksek fiyat ama makul"),
        (-100.0, False, "Negatif fiyat"),
        (0.0, False, "Sıfır fiyat"),
        (150_000_000.0, False, "Çok yüksek"),
    ]

    print("=== Sanity Check Testleri ===\n")
    for price, expected, description in test_cases:
        result = _is_sane(price, initial)
        status = "✓" if result == expected else "✗"
        print(f"{status} {description}: {price:,.2f} → {result}")

def test_strategy_selection():
    """Strateji seçim algoritmasını test et"""
    print("\n=== Strateji Seçim Testleri ===\n")

    # Senaryo 1: Tüm sonuçlar uyumlu
    print("Senaryo 1: Konsistent sonuçlar")
    results = {
        "json_ld": 1299.99,
        "meta_tags": 1300.0,
        "microdata": 1299.99,
        "selector": 1300.0,
    }
    price, source = _pick_best(results, 1500.0)
    print(f"  Seçilen: {price} ({source})")

    # Senaryo 2: Bir strateji hatalı
    print("\nSenaryo 2: Bir strateji dışarıda")
    results_with_error = {
        "json_ld": 1299.99,
        "meta_tags": 5000.0,  # Hata
        "microdata": 1299.99,
        "general": 1300.0,
    }
    price, source = _pick_best(results_with_error, 1500.0)
    print(f"  Seçilen: {price} ({source})")

    # Senaryo 3: Selector vs fallback
    print("\nSenaryo 3: Selector vs fallback strategileri")
    results_fallback = {
        "selector": 1299.99,      # Kalibre seçici
        "json_ld": 1299.99,       # Fallback
    }
    price, source = _pick_best(results_fallback, 1500.0)
    print(f"  Seçilen: {price} ({source}) [selector öncelik]")

def analyze_performance():
    """
    Farklı site türleri için strateji performansını analiz et
    """
    print("\n=== Strateji Performans Analizi ===\n")

    strategies_by_site = {
        "Trendyol": ["json_ld", "selector"],
        "Hepsiburada": ["json_ld", "meta_tags"],
        "Amazon": ["json_ld", "microdata"],
        "Genel E-ticaret": ["selector", "class_search"],
    }

    print("Önerilen fallback sırası:")
    for site, strategies in strategies_by_site.items():
        print(f"  {site}: {' → '.join(strategies)}")

def price_range_guide():
    """
    Fiyat aralığı rehberi
    """
    print("\n=== Makul Fiyat Aralığı (Türkiye) ===\n")

    ranges = {
        "Çok düşük": (0.01, 10),
        "Normal ürünler": (10, 10_000),
        "Pahalı ürünler": (10_000, 100_000),
        "Lüks/sınırlı": (100_000, 1_000_000),
        "Çok pahalı (araç vb)": (1_000_000, 10_000_000),
    }

    for category, (min_p, max_p) in ranges.items():
        print(f"  {category:20} → {min_p:>10,.0f} - {max_p:>10,.0f} TL")

if __name__ == "__main__":
    test_sanity_checks()
    test_strategy_selection()
    analyze_performance()
    price_range_guide()
    print("\n✓ Tüm testler tamamlandı\n")

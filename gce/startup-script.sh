#!/bin/bash
# =============================================================================
# startup-script.sh — Cymbal Superstore web server bootstrap
# Runs as root on first boot via instance metadata
# =============================================================================
set -euo pipefail

# --- Wait for apt lock then install ---
until apt-get -o DPkg::Lock::Timeout=120 update -y; do sleep 5; done
apt-get -o DPkg::Lock::Timeout=120 install -y apache2 php libapache2-mod-php8.2
systemctl enable apache2
systemctl start apache2

# --- Retrieve instance metadata ---
INSTANCE_NAME=$(curl -sf "http://metadata.google.internal/computeMetadata/v1/instance/name"    -H "Metadata-Flavor: Google")
INSTANCE_ZONE=$(curl -sf "http://metadata.google.internal/computeMetadata/v1/instance/zone"    -H "Metadata-Flavor: Google" | awk -F'/' '{print $NF}')
INSTANCE_IP=$(curl -sf   "http://metadata.google.internal/computeMetadata/v1/instance/network-interfaces/0/ip" -H "Metadata-Flavor: Google")

# --- Write the Cymbal Superstore index page ---
cat > /var/www/html/index.html <<HTML
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0"/>
  <title>Cymbal Superstore</title>
  <style>
    :root {
      --cyan:    #00BCD4;
      --indigo:  #3F51B5;
      --surface: #0D1117;
      --card:    #161B22;
      --border:  #30363D;
      --text:    #E6EDF3;
      --muted:   #8B949E;
      --green:   #3FB950;
      --yellow:  #D29922;
    }

    * { margin: 0; padding: 0; box-sizing: border-box; }

    body {
      font-family: 'Segoe UI', system-ui, sans-serif;
      background: var(--surface);
      color: var(--text);
      min-height: 100vh;
      display: flex;
      flex-direction: column;
    }

    /* ── Top bar ─────────────────────────────────────────── */
    header {
      background: linear-gradient(135deg, var(--indigo) 0%, #1a237e 100%);
      padding: 0 2rem;
      display: flex;
      align-items: center;
      justify-content: space-between;
      height: 64px;
      box-shadow: 0 2px 12px rgba(0,0,0,.5);
      position: sticky; top: 0; z-index: 100;
    }

    .logo {
      display: flex;
      align-items: center;
      gap: .75rem;
      text-decoration: none;
    }

    .logo-icon {
      width: 38px; height: 38px;
      background: var(--cyan);
      border-radius: 8px;
      display: flex; align-items: center; justify-content: center;
      font-size: 1.3rem;
    }

    .logo-text {
      font-size: 1.25rem;
      font-weight: 700;
      color: #fff;
      letter-spacing: .02em;
    }

    .logo-text span { color: var(--cyan); }

    nav { display: flex; gap: 1.5rem; }
    nav a {
      color: rgba(255,255,255,.75);
      text-decoration: none;
      font-size: .9rem;
      transition: color .2s;
    }
    nav a:hover { color: #fff; }

    /* ── Hero ────────────────────────────────────────────── */
    .hero {
      background:
        radial-gradient(ellipse at 70% 50%, rgba(0,188,212,.12) 0%, transparent 60%),
        radial-gradient(ellipse at 20% 80%, rgba(63,81,181,.15) 0%, transparent 55%),
        var(--surface);
      padding: 5rem 2rem 4rem;
      text-align: center;
    }

    .hero-badge {
      display: inline-block;
      background: rgba(0,188,212,.15);
      border: 1px solid rgba(0,188,212,.4);
      color: var(--cyan);
      font-size: .75rem;
      font-weight: 600;
      letter-spacing: .1em;
      text-transform: uppercase;
      padding: .3rem .9rem;
      border-radius: 999px;
      margin-bottom: 1.5rem;
    }

    .hero h1 {
      font-size: clamp(2rem, 5vw, 3.5rem);
      font-weight: 800;
      line-height: 1.15;
      margin-bottom: 1rem;
      background: linear-gradient(135deg, #fff 30%, var(--cyan));
      -webkit-background-clip: text;
      -webkit-text-fill-color: transparent;
    }

    .hero p {
      color: var(--muted);
      font-size: 1.1rem;
      max-width: 520px;
      margin: 0 auto 2.5rem;
      line-height: 1.6;
    }

    .hero-cta {
      display: inline-flex;
      align-items: center;
      gap: .5rem;
      background: var(--cyan);
      color: #000;
      font-weight: 700;
      padding: .8rem 2rem;
      border-radius: 8px;
      text-decoration: none;
      font-size: 1rem;
      transition: opacity .2s, transform .15s;
    }
    .hero-cta:hover { opacity: .88; transform: translateY(-1px); }

    /* ── Products grid ───────────────────────────────────── */
    .section { padding: 3.5rem 2rem; max-width: 1100px; margin: 0 auto; width: 100%; }

    .section-title {
      font-size: 1.4rem;
      font-weight: 700;
      margin-bottom: 1.75rem;
      display: flex;
      align-items: center;
      gap: .6rem;
    }
    .section-title::after {
      content: '';
      flex: 1;
      height: 1px;
      background: var(--border);
      margin-left: .5rem;
    }

    .products {
      display: grid;
      grid-template-columns: repeat(auto-fill, minmax(220px, 1fr));
      gap: 1.25rem;
    }

    .card {
      background: var(--card);
      border: 1px solid var(--border);
      border-radius: 12px;
      overflow: hidden;
      transition: transform .2s, border-color .2s;
    }
    .card:hover { transform: translateY(-3px); border-color: var(--cyan); }

    .card-thumb {
      height: 130px;
      display: flex; align-items: center; justify-content: center;
      font-size: 3rem;
      background: linear-gradient(135deg, #1a1f2e, #0d1117);
    }

    .card-body { padding: 1rem; }
    .card-name { font-weight: 600; font-size: .95rem; margin-bottom: .3rem; }
    .card-desc { color: var(--muted); font-size: .8rem; line-height: 1.4; margin-bottom: .75rem; }
    .card-footer { display: flex; align-items: center; justify-content: space-between; }
    .card-price { color: var(--cyan); font-weight: 700; font-size: 1rem; }
    .card-btn {
      background: rgba(0,188,212,.15);
      border: 1px solid rgba(0,188,212,.35);
      color: var(--cyan);
      border-radius: 6px;
      padding: .3rem .75rem;
      font-size: .8rem;
      cursor: pointer;
      transition: background .2s;
    }
    .card-btn:hover { background: rgba(0,188,212,.3); }

    /* ── Instance info banner ────────────────────────────── */
    .instance-banner {
      background: var(--card);
      border-top: 1px solid var(--border);
      border-bottom: 1px solid var(--border);
      padding: 1rem 2rem;
    }

    .instance-inner {
      max-width: 1100px;
      margin: 0 auto;
      display: flex;
      flex-wrap: wrap;
      gap: 2rem;
      align-items: center;
    }

    .instance-label {
      font-size: .7rem;
      text-transform: uppercase;
      letter-spacing: .1em;
      color: var(--muted);
      margin-bottom: .25rem;
    }

    .instance-value {
      font-family: 'Courier New', monospace;
      font-size: .9rem;
      color: var(--text);
    }

    .badge-live {
      display: inline-flex; align-items: center; gap: .4rem;
      background: rgba(63,185,80,.12);
      border: 1px solid rgba(63,185,80,.3);
      color: var(--green);
      font-size: .75rem;
      font-weight: 600;
      padding: .25rem .75rem;
      border-radius: 999px;
    }

    .badge-live::before {
      content: '';
      width: 7px; height: 7px;
      background: var(--green);
      border-radius: 50%;
      animation: pulse 1.8s infinite;
    }

    @keyframes pulse {
      0%, 100% { opacity: 1; }
      50%       { opacity: .3; }
    }

    /* ── GCP Architecture note ───────────────────────────── */
    .arch-note {
      max-width: 1100px;
      margin: 0 auto 3rem;
      padding: 0 2rem;
    }

    .arch-box {
      background: var(--card);
      border: 1px solid var(--border);
      border-left: 3px solid var(--indigo);
      border-radius: 8px;
      padding: 1.25rem 1.5rem;
      display: flex;
      flex-wrap: wrap;
      gap: 1.5rem;
      align-items: center;
    }

    .arch-item { display: flex; align-items: center; gap: .5rem; font-size: .85rem; }
    .arch-item .icon { font-size: 1.1rem; }
    .arch-arrow { color: var(--muted); font-size: .85rem; }

    /* ── Footer ──────────────────────────────────────────── */
    footer {
      margin-top: auto;
      background: var(--card);
      border-top: 1px solid var(--border);
      text-align: center;
      padding: 1.5rem;
      color: var(--muted);
      font-size: .8rem;
    }
  </style>
</head>
<body>

  <!-- Header -->
  <header>
    <a class="logo" href="#">
      <div class="logo-icon">🎵</div>
      <span class="logo-text">Cymbal <span>Superstore</span></span>
    </a>
    <nav>
      <a href="#">Shop</a>
      <a href="#">Deals</a>
      <a href="#">Support</a>
      <a href="#">My Account</a>
    </nav>
  </header>

  <!-- Hero -->
  <section class="hero">
    <div class="hero-badge">🛒 New arrivals · Spring 2024</div>
    <h1>Your tech life,<br/>elevated.</h1>
    <p>Discover the latest Cymbal gear — from wireless audio to smart home essentials, crafted for the way you live.</p>
    <a href="#" class="hero-cta">🛍️ Shop Now</a>
  </section>

  <!-- Instance info -->
  <div class="instance-banner">
    <div class="instance-inner">
      <span class="badge-live">LIVE</span>
      <div>
        <div class="instance-label">Instance</div>
        <div class="instance-value">${INSTANCE_NAME}</div>
      </div>
      <div>
        <div class="instance-label">Zone</div>
        <div class="instance-value">${INSTANCE_ZONE}</div>
      </div>
      <div>
        <div class="instance-label">Private IP</div>
        <div class="instance-value">${INSTANCE_IP}</div>
      </div>
    </div>
  </div>

  <!-- Architecture flow -->
  <div class="arch-note" style="padding-top:2rem">
    <div class="arch-box">
      <div class="arch-item"><span class="icon">🌐</span> Regional Ext. LB</div>
      <span class="arch-arrow">──▶</span>
      <div class="arch-item"><span class="icon">⚖️</span> Backend Service</div>
      <span class="arch-arrow">──▶</span>
      <div class="arch-item"><span class="icon">🔁</span> Managed Instance Group</div>
      <span class="arch-arrow">──▶</span>
      <div class="arch-item"><span class="icon">🖥️</span> <strong>${INSTANCE_NAME}</strong></div>
    </div>
  </div>

  <!-- Products -->
  <div class="section">
    <div class="section-title">🔥 Featured Products</div>
    <div class="products">
      <div class="card">
        <div class="card-thumb">🎧</div>
        <div class="card-body">
          <div class="card-name">Wireless Headphones Pro</div>
          <div class="card-desc">40h battery · Active noise cancellation · Hi-Res Audio</div>
          <div class="card-footer">
            <span class="card-price">\$129.99</span>
            <button class="card-btn">Add to cart</button>
          </div>
        </div>
      </div>
      <div class="card">
        <div class="card-thumb">⌚</div>
        <div class="card-body">
          <div class="card-name">Smart Watch Series 3</div>
          <div class="card-desc">GPS · Heart rate · 5 ATM water resistance</div>
          <div class="card-footer">
            <span class="card-price">\$199.99</span>
            <button class="card-btn">Add to cart</button>
          </div>
        </div>
      </div>
      <div class="card">
        <div class="card-thumb">🔌</div>
        <div class="card-body">
          <div class="card-name">USB-C Hub 7-in-1</div>
          <div class="card-desc">4K HDMI · 100W PD · SD card · USB 3.2</div>
          <div class="card-footer">
            <span class="card-price">\$39.99</span>
            <button class="card-btn">Add to cart</button>
          </div>
        </div>
      </div>
      <div class="card">
        <div class="card-thumb">🔊</div>
        <div class="card-body">
          <div class="card-name">Bluetooth Speaker Mini</div>
          <div class="card-desc">360° sound · IPX7 waterproof · 12h playtime</div>
          <div class="card-footer">
            <span class="card-price">\$59.99</span>
            <button class="card-btn">Add to cart</button>
          </div>
        </div>
      </div>
      <div class="card">
        <div class="card-thumb">⌨️</div>
        <div class="card-body">
          <div class="card-name">Mechanical Keyboard TKL</div>
          <div class="card-desc">Hot-swap · PBT keycaps · RGB per-key</div>
          <div class="card-footer">
            <span class="card-price">\$89.99</span>
            <button class="card-btn">Add to cart</button>
          </div>
        </div>
      </div>
      <div class="card">
        <div class="card-thumb">📷</div>
        <div class="card-body">
          <div class="card-name">Webcam 4K Ultra</div>
          <div class="card-desc">Sony sensor · Auto-focus · Built-in ring light</div>
          <div class="card-footer">
            <span class="card-price">\$79.99</span>
            <button class="card-btn">Add to cart</button>
          </div>
        </div>
      </div>
    </div>
  </div>

  <footer>
    © 2024 Cymbal Superstore Inc. · All rights reserved · Powered by Google Cloud
  </footer>

</body>
</html>
HTML
cat > /var/www/html/burn.php <<'PHPEOF'
<?php
$start = microtime(true);
$limit = isset($_GET['s']) ? (float)$_GET['s'] : 0.5;
while ((microtime(true) - $start) < $limit) { $x = sqrt(rand() * M_PI); }
echo json_encode(["instance" => gethostname(), "burned_seconds" => $limit]);
PHPEOF
systemctl restart apache2
echo "[cymbal-startup] Apache is up. Instance: ${INSTANCE_NAME} / Zone: ${INSTANCE_ZONE}"

#!/usr/bin/env bash
set -euo pipefail

CERT_NAME="PrismWheel Local Dev"

if security find-identity -v -p codesigning 2>/dev/null | grep -q "$CERT_NAME"; then
  echo "✅ 本机已存在代码签名证书: $CERT_NAME"
  echo "后续运行 ./scripts/bundle_app.sh release 将自动使用此证书，覆盖更新不再丢失辅助功能权限。"
  exit 0
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

cat > "$TMP_DIR/cert.cfg" <<EOF
[ req ]
distinguished_name = req_dn
x509_extensions = v3_codesign
prompt = no

[ req_dn ]
CN = ${CERT_NAME}

[ v3_codesign ]
basicConstraints = CA:FALSE
keyUsage = digitalSignature
extendedKeyUsage = codeSigning
EOF

echo "==> 生成本地自签名代码签名证书 (${CERT_NAME})..."
openssl req -x509 -newkey rsa:2048 -nodes \
  -keyout "$TMP_DIR/key.pem" \
  -out "$TMP_DIR/cert.pem" \
  -days 3650 \
  -config "$TMP_DIR/cert.cfg" 2>/dev/null

openssl pkcs12 -export \
  -out "$TMP_DIR/cert.p12" \
  -inkey "$TMP_DIR/key.pem" \
  -in "$TMP_DIR/cert.pem" \
  -passout pass:prismwheel 2>/dev/null

echo "==> 导入登录钥匙串（可能会弹出系统密码确认）..."
security import "$TMP_DIR/cert.p12" -k ~/Library/Keychains/login.keychain-db -P prismwheel -T /usr/bin/codesign
security add-trusted-cert -d -r trustRoot -k ~/Library/Keychains/login.keychain-db "$TMP_DIR/cert.pem"

echo "✅ 证书配置完成！现在运行 ./scripts/bundle_app.sh release 即可自动绑定固定签名身份。"

echo "== benchmark programs (bench/)"
if command -v g++ >/dev/null && [[ -f /usr/include/openssl/evp.h ]]; then
  out=$(python3 -I bench/run.py --check 2>&1) && ok "$out" || bad "bench --check" "$out"
else
  skp "bench --check" "no g++ or no OpenSSL headers"
fi

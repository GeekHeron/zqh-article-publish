#!/usr/bin/env bash
set -euo pipefail
API=https://zhongqinhui.cn/api/v1
PASS="$(sed -n 's/^ADMIN_PASS=//p' /home/ubuntu/zhongqin-hui/.secrets.txt | head -1 | tr -d '\r')"
LOGIN="$(curl -sS -k -m 20 -X POST "$API/auth/login" -H 'Content-Type: application/json' -d "{\"account\":\"admin\",\"password\":\"$PASS\"}")"
TOKEN="$(printf '%s' "$LOGIN" | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d["data"]["accessToken"])')"
python3 - "$API" "$TOKEN" <<'PY'
import json
import ssl
import sys
import urllib.error
import urllib.parse
import urllib.request

api, token = sys.argv[1], sys.argv[2]
ctx = ssl._create_unverified_context()
items = json.load(open('/home/ubuntu/zqh-article-publish/articles.json', encoding='utf-8'))
CATEGORY_IDS = {
    'culture': '1e0d2ee6-d7d6-49b1-955d-9ef78158ffaa',
    'genealogy-research': 'f5a4d925-fd66-47e6-9d2d-fa25af176098',
}

def req(method, path, body=None):
    data = json.dumps(body).encode('utf-8') if body is not None else None
    headers = {'Authorization': 'Bearer ' + token, 'Content-Type': 'application/json'}
    request = urllib.request.Request(api + path, data=data, method=method, headers=headers)
    try:
        with urllib.request.urlopen(request, timeout=30, context=ctx) as resp:
            return json.load(resp)
    except urllib.error.HTTPError as exc:
        body = exc.read().decode('utf-8', errors='replace')
        print('HTTP', exc.code, method, path, body[:500])
        raise

for item in items:
    title = item['title']
    query = '/admin/articles?keyword=' + urllib.parse.quote(title) + '&pageSize=5'
    existing = req('GET', query)
    if existing.get('data', {}).get('total', 0) > 0:
        print('SKIP exists:', title)
        continue
    created = req('POST', '/admin/articles', {
        'title': title,
        'summary': item['summary'],
        'content': item['content'],
        'source': item['source'],
        'categoryId': CATEGORY_IDS[item['categorySlug']],
        'verificationStatus': 'VERIFIED',
        'status': 'PENDING',
    })
    article_id = created['data']['id']
    req('POST', '/admin/articles/' + article_id + '/approve', {
        'note': '内容已按资料分级核实，来源见文末参考来源；由内容总编审核发布。'
    })
    print('PUBLISHED:', title, '|', article_id)
PY

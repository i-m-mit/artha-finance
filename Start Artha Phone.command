#!/bin/zsh -l
cd -- "${0:A:h}" || exit 1
echo "Mac: http://127.0.0.1:4174 uses SQLite. Native app: use the iPhone sync URL below on trusted Wi-Fi. Safari HTTP is preview only."
echo 'Keep this window open. Press Control-C to stop.'
ARTHA_PHONE_HTTP=1 HOST=0.0.0.0 PORT=4174 node server.mjs

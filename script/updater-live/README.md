# xixo-updater, live

A small stack that runs the real updater and gate against ghcr.io on any
Docker host, with one `xixo-link` container for the gate to move. It is the
place to watch what the suite can only assert: a refused build, a rollback,
and a pinned build that `docker compose up -d` leaves alone. What each run
found is written up on the issue that asked for it.

```sh
docker compose -f script/updater-live/compose.yml up -d
```

The updater follows the `main` channel, so every push to main that CI signs
reaches the stack within about 20 minutes. The gate keeps only `xixo-link`,
and the link container only sleeps, so nothing here needs a xixo server.

## What to look at

```sh
docker compose -f script/updater-live/compose.yml logs updater gate
docker cp updater-live-updater-1:/var/lib/xixo-updates/state/events.jsonl - | tar -xO
docker cp updater-live-updater-1:/var/lib/xixo-updates/state/status.json - | tar -xO
```

`events.jsonl` holds every check, pull, swap, rollback, and refusal. A
`refuse` event means a build carried no attestation from `xixo/xixo`, and a
`check` event with an error means the registry or sigstore did not answer.

## Watch a rollback

Set `LIVE_EXPECT` to the version the link container runs now. Its health
check then passes only for that build, so the next build CI signs comes up
unhealthy, the gate puts the one before back, and the updater marks the new
digest bad and does not try it again.

```sh
LIVE_EXPECT="$(docker exec updater-live-link-1 /usr/local/bin/xixo-link version)" \
  docker compose -f script/updater-live/compose.yml up -d link
```

Unset it the same way, with `LIVE_EXPECT=` in front, once the rollback has
been seen. The build marked bad stays bad, and the build after it is taken.

## Ask the gate directly

The gate answers on a socket in the `updater-live_gate` volume. A kind it
does not keep, or a digest with no attestation, is refused and logged:

```sh
docker run --rm -v updater-live_gate:/g:ro curlimages/curl -s --unix-socket /g/gate.sock \
  -X POST -H 'Content-Type: application/json' \
  -d '{"kind":"masks","digest":"sha256:0000000000000000000000000000000000000000000000000000000000000000"}' \
  http://gate/swap
```

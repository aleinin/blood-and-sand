# Relay

`relay.py` passes messages between a host and friends who have the room code. It stores nothing, logs no player data, and needs only Python 3.9+. Traffic is not encrypted, so the game sends only names, inputs and fight state.

- Run locally: `python relay.py --port 7777 --bind 127.0.0.1` (add `--delay-ms 40` to imitate distance)
- Install on Debian: copy `relay.py` to `/opt/blood-and-sand-relay/`, copy the `.service` file to `/etc/systemd/system/`, run `systemctl daemon-reload` and `systemctl enable --now blood-and-sand-relay`, then open TCP 7777.
- Remove: `systemctl disable --now blood-and-sand-relay`, delete both files, and run `ufw delete allow 7777/tcp`.
- Move it: change `data/network.json` and publish a new build. For one run, use `-- --relay=host:port`.

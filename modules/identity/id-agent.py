#!/usr/bin/env python3
"""
NGFW Identity Agent — RADIUS Accounting tinglaydi va nftables user_group
mapiga foydalanuvchi -> guruh yozuvlarini qo'shadi.

Acct-Start  -> mapiga yozuv qo'shiladi
Acct-Stop   -> yozuv o'chiriladi
Acct-Interim-Update -> timeout yangilanadi

Konfig: /etc/ngfw/id-agent.yaml
"""
from __future__ import annotations

import logging
import subprocess
import sys
from pathlib import Path

import yaml
from pyrad.dictionary import Dictionary
from pyrad.packet import AccountingPacket
from pyrad.server import Server, RemoteHost

CONFIG = Path("/etc/ngfw/id-agent.yaml")

log = logging.getLogger("ngfw-id-agent")


def nft(*args: str) -> None:
    """nft CLI wrapper; xatolarni yutib log qiladi."""
    try:
        subprocess.run(["nft", *args], check=True, capture_output=True, text=True)
    except subprocess.CalledProcessError as exc:
        log.warning("nft failed: %s | stderr=%s", " ".join(args), exc.stderr.strip())


class IdentityServer(Server):
    def __init__(self, cfg: dict):
        super().__init__(
            addresses=[cfg.get("listen", "0.0.0.0")],
            acctport=cfg.get("acct_port", 1813),
            dict=Dictionary(cfg.get("dictionary", "/usr/share/freeradius/dictionary")),
        )
        self.group_map: dict[str, int] = cfg["group_map"]
        self.default_group: int = cfg.get("default_group", 0)
        for host, secret in cfg["clients"].items():
            self.hosts[host] = RemoteHost(host, secret.encode(), host)

    def resolve_group(self, pkt: AccountingPacket) -> int:
        for attr in ("Filter-Id", "Class", "NAS-Identifier"):
            val = pkt.get(attr)
            if val and str(val[0]) in self.group_map:
                return self.group_map[str(val[0])]
        return self.default_group

    def HandleAcctPacket(self, pkt: AccountingPacket) -> None:  # noqa: N802
        status = int(pkt["Acct-Status-Type"][0])
        ip = pkt.get("Framed-IP-Address")
        user = pkt.get("User-Name", ["<unknown>"])[0]
        if not ip:
            return
        ip_str = str(ip[0])

        if status == 1:    # Start
            grp = self.resolve_group(pkt)
            log.info("Acct-Start: user=%s ip=%s group=%d", user, ip_str, grp)
            nft("add", "element", "inet", "ngfw", "user_group",
                f"{{ {ip_str} : {grp} }}")
        elif status == 2:  # Stop
            log.info("Acct-Stop: user=%s ip=%s", user, ip_str)
            nft("delete", "element", "inet", "ngfw", "user_group",
                f"{{ {ip_str} }}")
        # Interim (3) — hozircha e'tibor bermaymiz

        reply = self.CreateReplyPacket(pkt)
        self.SendReplyPacket(pkt.fd, reply)


def main() -> int:
    logging.basicConfig(
        level=logging.INFO,
        format="%(asctime)s %(levelname)s %(message)s",
    )
    if not CONFIG.exists():
        log.error("Konfig topilmadi: %s", CONFIG)
        return 1
    cfg = yaml.safe_load(CONFIG.read_text())

    # nftables mapi mavjudligiga ishonch hosil qilamiz
    nft("add", "map", "inet", "ngfw", "user_group",
        "{ type ipv4_addr : mark ; flags timeout ; timeout 12h ; }")

    srv = IdentityServer(cfg)
    log.info("Listening RADIUS acct on %s:%d", cfg.get("listen", "0.0.0.0"),
             cfg.get("acct_port", 1813))
    srv.Run()
    return 0


if __name__ == "__main__":
    sys.exit(main())

"""Write the demo tunnel set the listing screenshots are taken with.

The app restores this from Settings -> Backup and restore -> Restore from
backup: it is the same flat JSON the tunnel store keeps, one object per tunnel
(see pages/Backup.ets). Writing it once beats typing five configurations on
three emulators, and the names are exactly the ones the screenshots should
show.
"""

import base64
import json
import os
import sys

OUT = os.path.join(os.path.dirname(__file__), '..', 'build', 'listing', 'wg-tunnels.json')

TUNNELS = [
    ('Home NAS', 'nas.home.lan', 51820, '10.66.0.2/32'),
    ('Office', 'office.example.net', 51820, '10.66.0.3/32'),
    ('Travel', 'travel.example.net', 51820, '10.66.0.4/32'),
    ('Lab', '10.255.255.1', 51820, '10.66.0.5/32'),
]


def key() -> str:
    return base64.b64encode(os.urandom(32)).decode('ascii')


def tunnel(index: int, name: str, host: str, port: int, address: str) -> dict:
    return {
        'id': str(1900000000000 + index),
        'name': name,
        'address': address,
        'dns': '1.1.1.1',
        'privateKey': key(),
        'publicKey': '',
        'mtu': 1420,
        'peers': [{
            'publicKey': key(),
            'presharedKey': '',
            'host': host,
            'port': port,
            'allowedIPs': '0.0.0.0/0',
            'keepalive': 25,
        }],
        'excludedApps': '',
        'awg': False,
        'group': '',
        'listenPort': 0,
    }


def main() -> None:
    data = [tunnel(i, *t) for i, t in enumerate(TUNNELS, start=1)]
    envelope = {'app': 'wg-tunnel', 'version': 1, 'tunnels': data}
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, 'w', encoding='utf-8') as handle:
        json.dump(envelope, handle, ensure_ascii=False)
    print(OUT, len(data), 'tunnels')


if __name__ == '__main__':
    sys.exit(main())

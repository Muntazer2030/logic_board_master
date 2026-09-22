"""Builds the golden transcript that BoardMaster's BLE provisioning is tested
against.

Espressif's own reference client (ESP-IDF tools/esp_prov) talks to a small
simulator of the board's side of the protocol, with fixed keys, and every
request and response is recorded. The Dart test then replays it: BoardMaster
must send byte-identical requests and accept the same responses, which shows
it speaks the same protocol as Espressif's tools without needing a board.

The reference client verifies the device's proof itself, so it also checks
the simulator.

    set IDF_PATH=C:/Users/you/esp/esp-idf-v5.5.1
    python test/fixtures/make_provisioning_transcript.py
"""

import hashlib
import json
import os
import sys

from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import x25519
from cryptography.hazmat.primitives.ciphers import Cipher, algorithms, modes

IDF_PATH = os.environ.get("IDF_PATH")
if not IDF_PATH:
    sys.exit("Set IDF_PATH to an ESP-IDF 5.x checkout first.")
sys.path.insert(0, os.path.join(IDF_PATH, "tools", "esp_prov"))

import proto  # noqa: E402  (ESP-IDF's generated protobuf modules)
from prov import custom_prov, wifi_prov  # noqa: E402
from security import security1  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))

POP = "logic123"
SSID = "Lab-WiFi"
PASSPHRASE = "correct horse"
LAB_CONFIG = '{"broker":"192.168.0.110","port":1883,"id":"BOARD_003"}'

CLIENT_PRIVATE = bytes(range(1, 33))
DEVICE_PRIVATE = bytes(range(101, 133))
DEVICE_RANDOM = bytes(range(200, 216))


def raw_public(private):
    return private.public_key().public_bytes(
        serialization.Encoding.Raw, serialization.PublicFormat.Raw
    )


class DeviceSimulator:
    """The board's side: protocomm security 1 plus the prov-config and
    lab-config endpoints, mirroring components/protocomm/src/security/
    security1.c and our ble_provisioning.c."""

    def __init__(self):
        self.private = x25519.X25519PrivateKey.from_private_bytes(DEVICE_PRIVATE)
        self.public = raw_public(self.private)
        self.cipher = None
        self.client_public = None
        self.status_polls = 0

    def crypt(self, data):
        # One CTR context for both directions, as mbedtls is used on the board.
        return self.cipher.update(data)

    def handle(self, endpoint, request):
        if endpoint == "prov-session":
            return self._session(request)
        if endpoint == "prov-config":
            return self._config(request)
        if endpoint == "lab-config":
            received = self.crypt(request).decode()
            assert json.loads(received) == json.loads(LAB_CONFIG), received
            # strlen(reply) + 1 on the board, so the terminator is included.
            return self.crypt(b'{"status":"ok"}\x00')
        raise ValueError(endpoint)

    def _session(self, request):
        message = proto.session_pb2.SessionData()
        message.ParseFromString(request)
        reply = proto.session_pb2.SessionData()
        reply.sec_ver = proto.session_pb2.SecScheme1

        if message.sec1.msg == proto.sec1_pb2.Session_Command0:
            self.client_public = message.sec1.sc0.client_pubkey
            shared = self.private.exchange(
                x25519.X25519PublicKey.from_public_bytes(self.client_public)
            )
            digest = hashlib.sha256(POP.encode()).digest()
            key = bytes(a ^ b for a, b in zip(shared, digest))
            self.cipher = Cipher(algorithms.AES(key), modes.CTR(DEVICE_RANDOM)).encryptor()

            reply.sec1.msg = proto.sec1_pb2.Session_Response0
            reply.sec1.sr0.status = proto.constants_pb2.Success
            reply.sec1.sr0.device_pubkey = self.public
            reply.sec1.sr0.device_random = DEVICE_RANDOM
            return reply.SerializeToString()

        # Session_Command1
        proof = self.crypt(message.sec1.sc1.client_verify_data)
        assert proof == self.public, "client proof does not decrypt to our key"
        reply.sec1.msg = proto.sec1_pb2.Session_Response1
        reply.sec1.sr1.status = proto.constants_pb2.Success
        reply.sec1.sr1.device_verify_data = self.crypt(self.client_public)
        return reply.SerializeToString()

    def _config(self, request):
        message = proto.wifi_config_pb2.WiFiConfigPayload()
        message.ParseFromString(self.crypt(request))
        reply = proto.wifi_config_pb2.WiFiConfigPayload()

        if message.msg == proto.wifi_config_pb2.TypeCmdSetConfig:
            assert message.cmd_set_config.ssid == SSID.encode()
            assert message.cmd_set_config.passphrase == PASSPHRASE.encode()
            reply.msg = proto.wifi_config_pb2.TypeRespSetConfig
            reply.resp_set_config.status = proto.constants_pb2.Success
        elif message.msg == proto.wifi_config_pb2.TypeCmdApplyConfig:
            reply.msg = proto.wifi_config_pb2.TypeRespApplyConfig
            reply.resp_apply_config.status = proto.constants_pb2.Success
        else:
            # Connecting on the first poll, connected on the second, so the
            # client's polling loop is exercised.
            self.status_polls += 1
            reply.msg = proto.wifi_config_pb2.TypeRespGetStatus
            reply.resp_get_status.status = proto.constants_pb2.Success
            if self.status_polls == 1:
                reply.resp_get_status.sta_state = proto.wifi_constants_pb2.Connecting
            else:
                reply.resp_get_status.sta_state = proto.wifi_constants_pb2.Connected
                reply.resp_get_status.connected.ip4_addr = "192.168.0.123"
                reply.resp_get_status.connected.auth_mode = proto.wifi_constants_pb2.WPA2_PSK
                reply.resp_get_status.connected.ssid = SSID.encode()
                reply.resp_get_status.connected.channel = 6
        return self.crypt(reply.SerializeToString())


def main():
    # Pin the reference client's otherwise random key.
    fixed = x25519.X25519PrivateKey.from_private_bytes(CLIENT_PRIVATE)
    security1.X25519PrivateKey.generate = staticmethod(lambda: fixed)

    device = DeviceSimulator()
    steps = []

    def exchange(endpoint, request_text):
        request = request_text.encode("latin-1")
        response = device.handle(endpoint, request)
        steps.append({"endpoint": endpoint, "request": request.hex(), "response": response.hex()})
        return response.decode("latin-1")

    # Session, exactly as esp_prov.py establishes it.
    client = security1.Security1(POP, False)
    response = None
    while True:
        request = client.security1_session(response)
        if request is None:
            break
        response = exchange("prov-session", request)

    custom_prov.custom_data_response(
        client, exchange("lab-config", custom_prov.custom_data_request(client, LAB_CONFIG))
    )

    status = wifi_prov.config_set_config_response(
        client, exchange("prov-config", wifi_prov.config_set_config_request(client, SSID, PASSPHRASE))
    )
    assert status == 0
    status = wifi_prov.config_apply_config_response(
        client, exchange("prov-config", wifi_prov.config_apply_config_request(client))
    )
    assert status == 0
    for expected in ("connecting", "connected"):
        state = wifi_prov.config_get_status_response(
            client, exchange("prov-config", wifi_prov.config_get_status_request(client))
        )
        assert state == expected, state

    transcript = {
        "generated_by": "ESP-IDF tools/esp_prov (reference client) + device simulator",
        "pop": POP,
        "ssid": SSID,
        "passphrase": PASSPHRASE,
        "lab_config": LAB_CONFIG,
        "client_private_key": CLIENT_PRIVATE.hex(),
        "steps": steps,
    }
    path = os.path.join(HERE, "provisioning_transcript.json")
    with open(path, "w", encoding="utf-8") as handle:
        json.dump(transcript, handle, indent=2)
    print("Wrote %d steps to %s" % (len(steps), path))


if __name__ == "__main__":
    main()

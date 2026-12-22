#!/usr/bin/env python3
"""Generate and independently cross-check Dogecoin wallet test vectors.

Primary path (writes spec/test-vectors.json):
  hashlib / hmac / PBKDF2 + coincurve (libsecp256k1) + a local Base58Check encoder.

Independent verification path:
  `mnemonic` for BIP39, `ecdsa` for RFC6979 signing, `base58` for addresses/WIF,
  and a second BIP32 implementation.

Both paths must agree exactly or the script exits non-zero.
"""

from __future__ import annotations

import hashlib
import hmac
import json
import os
import struct
import sys
from pathlib import Path

from coincurve import PrivateKey, PublicKey
import base58 as base58_lib
from ecdsa import SECP256k1, SigningKey, VerifyingKey, util
from mnemonic import Mnemonic

ROOT = Path(__file__).resolve().parents[2]
SPEC_DIR = ROOT / "spec"
WORDLIST_PATH = Path(__file__).resolve().parent / "english.txt"
OUT_PATH = SPEC_DIR / "test-vectors.json"

MNEMONIC = (
    "abandon abandon abandon abandon abandon abandon "
    "abandon abandon abandon abandon abandon about"
)
PASSPHRASE = ""

# Deterministic funding outpoint used only inside the signed-transaction vector.
PREV_TXID = "11" * 32
PREV_VOUT = 0
PREV_VALUE = 5_000_000_000  # 50 DOGE
SEND_AMOUNT = 1_000_000_000  # 10 DOGE
FEE_KOINU = 226_000  # 226-byte estimate * 1000 koinu/byte (0.01 DOGE/kB)

MAINNET = {
    "name": "mainnet",
    "coin_type": 3,
    "path": "m/44'/3'/0'/0/0",
    "change_path": "m/44'/3'/0'/0/1",
    "p2pkh_version": 0x1E,
    "wif_version": 0x9E,
}
TESTNET = {
    "name": "testnet",
    "coin_type": 1,
    "path": "m/44'/1'/0'/0/0",
    "change_path": "m/44'/1'/0'/0/1",
    "p2pkh_version": 0x71,
    "wif_version": 0xF1,
}

BASE58_ALPHABET = "123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz"
SECP_N = 0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEBAAEDCE6AF48A03BBFD25E8CD0364141
HARDENED = 0x80000000


def sha256(data: bytes) -> bytes:
    return hashlib.sha256(data).digest()


def hash256(data: bytes) -> bytes:
    return sha256(sha256(data))


def hash160(data: bytes) -> bytes:
    return hashlib.new("ripemd160", sha256(data)).digest()


def hmac_sha512(key: bytes, data: bytes) -> bytes:
    return hmac.new(key, data, hashlib.sha512).digest()


def load_wordlist() -> list[str]:
    words = WORDLIST_PATH.read_text(encoding="utf-8").splitlines()
    if len(words) != 2048:
        raise SystemExit(f"expected 2048 BIP39 words, got {len(words)}")
    return words


def entropy_to_mnemonic(entropy: bytes, wordlist: list[str]) -> str:
    if len(entropy) != 16:
        raise ValueError("this generator only emits 12-word mnemonics")
    checksum = sha256(entropy)[0] >> 4
    bits = int.from_bytes(entropy, "big") << 4 | checksum
    words = []
    for i in range(12):
        index = (bits >> (11 * (11 - i))) & 0x7FF
        words.append(wordlist[index])
    return " ".join(words)


def mnemonic_to_entropy(mnemonic: str, wordlist: list[str]) -> bytes:
    words = mnemonic.split()
    if len(words) != 12:
        raise ValueError("expected 12 words")
    bits = 0
    for word in words:
        bits = (bits << 11) | wordlist.index(word)
    checksum = bits & 0xF
    entropy = (bits >> 4).to_bytes(16, "big")
    if sha256(entropy)[0] >> 4 != checksum:
        raise ValueError("invalid BIP39 checksum")
    return entropy


def mnemonic_to_seed(mnemonic: str, passphrase: str = "") -> bytes:
    return hashlib.pbkdf2_hmac(
        "sha512",
        mnemonic.encode("utf-8"),
        ("mnemonic" + passphrase).encode("utf-8"),
        2048,
        dklen=64,
    )


def ser32(i: int) -> bytes:
    return struct.pack(">I", i)


def compressed_pubkey(priv: bytes) -> bytes:
    return PrivateKey(priv).public_key.format(compressed=True)


def base58_encode(data: bytes) -> str:
    n = int.from_bytes(data, "big")
    chars = []
    while n > 0:
        n, rem = divmod(n, 58)
        chars.append(BASE58_ALPHABET[rem])
    pad = 0
    for byte in data:
        if byte == 0:
            pad += 1
        else:
            break
    return "1" * pad + "".join(reversed(chars or ["1"] if n == 0 and not chars else chars))


def base58check_encode(payload: bytes) -> str:
    checksum = hash256(payload)[:4]
    return base58_encode(payload + checksum)


def p2pkh_address(pubkey: bytes, version: int) -> str:
    return base58check_encode(bytes([version]) + hash160(pubkey))


def wif_encode(priv: bytes, version: int) -> str:
    return base58check_encode(bytes([version]) + priv + b"\x01")


class HDNode:
    def __init__(self, private_key: bytes, chain_code: bytes):
        self.private_key = private_key
        self.chain_code = chain_code

    @classmethod
    def master(cls, seed: bytes) -> "HDNode":
        I = hmac_sha512(b"Bitcoin seed", seed)
        key, chain = I[:32], I[32:]
        if int.from_bytes(key, "big") == 0 or int.from_bytes(key, "big") >= SECP_N:
            raise ValueError("invalid master key")
        return cls(key, chain)

    def child(self, index: int) -> "HDNode":
        if index >= HARDENED:
            data = b"\x00" + self.private_key + ser32(index)
        else:
            data = compressed_pubkey(self.private_key) + ser32(index)
        I = hmac_sha512(self.chain_code, data)
        il, chain = I[:32], I[32:]
        il_int = int.from_bytes(il, "big")
        if il_int >= SECP_N:
            raise ValueError("invalid child IL")
        child_int = (il_int + int.from_bytes(self.private_key, "big")) % SECP_N
        if child_int == 0:
            raise ValueError("invalid child key")
        return HDNode(child_int.to_bytes(32, "big"), chain)

    def derive(self, path: str) -> "HDNode":
        if not path.startswith("m/"):
            raise ValueError(path)
        node = self
        for part in path[2:].split("/"):
            hardened = part.endswith("'")
            n = int(part[:-1] if hardened else part)
            node = node.child(n + HARDENED if hardened else n)
        return node


def encode_varint(n: int) -> bytes:
    if n < 0xFD:
        return bytes([n])
    if n <= 0xFFFF:
        return b"\xfd" + struct.pack("<H", n)
    if n <= 0xFFFFFFFF:
        return b"\xfe" + struct.pack("<I", n)
    return b"\xff" + struct.pack("<Q", n)


def p2pkh_script(pubkey_hash: bytes) -> bytes:
    return bytes([0x76, 0xA9, 0x14]) + pubkey_hash + bytes([0x88, 0xAC])


def serialize_output(value: int, script: bytes) -> bytes:
    return struct.pack("<Q", value) + encode_varint(len(script)) + script


def unsigned_preimage(
    prev_txid_le: bytes,
    prev_vout: int,
    script_pubkey: bytes,
    outputs: list[tuple[int, bytes]],
) -> bytes:
    """Legacy SIGHASH_ALL preimage for a single-input P2PKH spend."""
    tx = b""
    tx += struct.pack("<I", 1)  # version
    tx += encode_varint(1)
    tx += prev_txid_le
    tx += struct.pack("<I", prev_vout)
    tx += encode_varint(len(script_pubkey))
    tx += script_pubkey
    tx += struct.pack("<I", 0xFFFFFFFF)
    tx += encode_varint(len(outputs))
    for value, script in outputs:
        tx += serialize_output(value, script)
    tx += struct.pack("<I", 0)  # locktime
    tx += struct.pack("<I", 1)  # SIGHASH_ALL
    return tx


def signed_tx(
    prev_txid_le: bytes,
    prev_vout: int,
    script_sig: bytes,
    outputs: list[tuple[int, bytes]],
) -> bytes:
    tx = b""
    tx += struct.pack("<I", 1)
    tx += encode_varint(1)
    tx += prev_txid_le
    tx += struct.pack("<I", prev_vout)
    tx += encode_varint(len(script_sig))
    tx += script_sig
    tx += struct.pack("<I", 0xFFFFFFFF)
    tx += encode_varint(len(outputs))
    for value, script in outputs:
        tx += serialize_output(value, script)
    tx += struct.pack("<I", 0)
    return tx


def der_low_s(priv: bytes, digest: bytes) -> bytes:
    der = PrivateKey(priv).sign(digest, hasher=None)
    # coincurve / libsecp256k1 already produces canonical low-S DER.
    return der


def account_vectors(seed: bytes, net: dict) -> dict:
    master = HDNode.master(seed)
    node = master.derive(net["path"])
    change = master.derive(net["change_path"])
    pub = compressed_pubkey(node.private_key)
    change_pub = compressed_pubkey(change.private_key)
    address = p2pkh_address(pub, net["p2pkh_version"])
    change_address = p2pkh_address(change_pub, net["p2pkh_version"])
    recipient_hash = hash160(change_pub)
    sender_hash = hash160(pub)

    change_value = PREV_VALUE - SEND_AMOUNT - FEE_KOINU
    outputs = [
        (SEND_AMOUNT, p2pkh_script(recipient_hash)),
        (change_value, p2pkh_script(sender_hash)),
    ]
    prev_txid_le = bytes.fromhex(PREV_TXID)[::-1]
    script_pubkey = p2pkh_script(sender_hash)
    preimage = unsigned_preimage(prev_txid_le, PREV_VOUT, script_pubkey, outputs)
    sighash = hash256(preimage)
    der = der_low_s(node.private_key, sighash)
    script_sig = (
        encode_varint(len(der) + 1)
        + der
        + bytes([0x01])
        + encode_varint(len(pub))
        + pub
    )
    raw = signed_tx(prev_txid_le, PREV_VOUT, script_sig, outputs)
    txid = hash256(raw)[::-1].hex()

    # Verify the signature with coincurve before recording it.
    PublicKey(pub).verify(der, sighash, hasher=None)

    return {
        "network": net["name"],
        "derivation_path": net["path"],
        "change_path": net["change_path"],
        "private_key_hex": node.private_key.hex(),
        "public_key_compressed_hex": pub.hex(),
        "wif": wif_encode(node.private_key, net["wif_version"]),
        "address": address,
        "change_address": change_address,
        "hash160_hex": sender_hash.hex(),
        "signed_transaction": {
            "description": (
                "Single P2PKH input funded by the vector outpoint, paying "
                "change_address and returning change to address. "
                "SIGHASH_ALL, RFC6979, low-S canonical DER."
            ),
            "prev_txid": PREV_TXID,
            "prev_vout": PREV_VOUT,
            "prev_value_koinu": PREV_VALUE,
            "recipient_address": change_address,
            "amount_koinu": SEND_AMOUNT,
            "fee_koinu": FEE_KOINU,
            "change_koinu": change_value,
            "sighash_preimage_hex": preimage.hex(),
            "sighash_hex": sighash.hex(),
            "signature_der_hex": der.hex(),
            "script_sig_hex": script_sig.hex(),
            "raw_hex": raw.hex(),
            "txid": txid,
            "size_bytes": len(raw),
        },
    }


def independent_bip32(seed: bytes, path: str) -> bytes:
    """Second BIP32 implementation using a different control-flow layout."""
    digest = hmac.new(b"Bitcoin seed", seed, hashlib.sha512).digest()
    k = int.from_bytes(digest[:32], "big")
    c = digest[32:]
    for raw in path.split("/")[1:]:
        hard = raw.endswith("'")
        index = int(raw[:-1] if hard else raw) + (HARDENED if hard else 0)
        if hard:
            data = b"\x00" + k.to_bytes(32, "big") + index.to_bytes(4, "big")
        else:
            pub = PrivateKey(k.to_bytes(32, "big")).public_key.format(compressed=True)
            data = pub + index.to_bytes(4, "big")
        digest = hmac.new(c, data, hashlib.sha512).digest()
        k = (int.from_bytes(digest[:32], "big") + k) % SECP_N
        c = digest[32:]
        if k == 0:
            raise ValueError("bad child")
    return k.to_bytes(32, "big")


def independent_sign(priv: bytes, digest: bytes) -> bytes:
    sk = SigningKey.from_string(priv, curve=SECP256k1)
    return sk.sign_digest_deterministic(
        digest, hashfunc=hashlib.sha256, sigencode=util.sigencode_der_canonize
    )


def verify_independent(vectors: dict) -> None:
    mnemo = Mnemonic("english")
    if not mnemo.check(vectors["mnemonic"]):
        raise SystemExit("mnemonic library rejected the test mnemonic")
    seed_hex = mnemo.to_seed(vectors["mnemonic"], passphrase=vectors["passphrase"]).hex()
    if seed_hex != vectors["seed_hex"]:
        raise SystemExit("BIP39 seed mismatch against mnemonic library")
    if mnemo.to_entropy(vectors["mnemonic"]).hex() != vectors["entropy_hex"]:
        raise SystemExit("BIP39 entropy mismatch against mnemonic library")

    seed = bytes.fromhex(vectors["seed_hex"])
    for net_name, version_p2pkh, version_wif in (
        ("mainnet", 0x1E, 0x9E),
        ("testnet", 0x71, 0xF1),
    ):
        node = vectors[net_name]
        priv = independent_bip32(seed, node["derivation_path"])
        if priv.hex() != node["private_key_hex"]:
            raise SystemExit(f"{net_name} BIP32 private key mismatch")

        sk = SigningKey.from_string(priv, curve=SECP256k1)
        vk = sk.get_verifying_key()
        x = vk.pubkey.point.x()
        y = vk.pubkey.point.y()
        prefix = b"\x02" if y % 2 == 0 else b"\x03"
        pub = prefix + x.to_bytes(32, "big")
        if pub.hex() != node["public_key_compressed_hex"]:
            raise SystemExit(f"{net_name} compressed pubkey mismatch")

        payload = bytes([version_p2pkh]) + hashlib.new("ripemd160", hashlib.sha256(pub).digest()).digest()
        address = base58_lib.b58encode_check(payload).decode()
        if address != node["address"]:
            raise SystemExit(f"{net_name} address mismatch: {address} vs {node['address']}")

        wif_payload = bytes([version_wif]) + priv + b"\x01"
        wif = base58_lib.b58encode_check(wif_payload).decode()
        if wif != node["wif"]:
            raise SystemExit(f"{net_name} WIF mismatch")

        tx = node["signed_transaction"]
        der = independent_sign(priv, bytes.fromhex(tx["sighash_hex"]))
        if der.hex() != tx["signature_der_hex"]:
            raise SystemExit(f"{net_name} RFC6979 DER signature mismatch")
        vk.verify_digest(der, bytes.fromhex(tx["sighash_hex"]), sigdecode=util.sigdecode_der)

        raw = bytes.fromhex(tx["raw_hex"])
        txid = hashlib.sha256(hashlib.sha256(raw).digest()).digest()[::-1].hex()
        if txid != tx["txid"]:
            raise SystemExit(f"{net_name} txid mismatch")

        # Confirm low-S
        r, s = util.sigdecode_der(der, SECP256k1.order)
        if s > SECP256k1.order // 2:
            raise SystemExit(f"{net_name} signature is not low-S")

        # Address prefixes
        if net_name == "mainnet" and not node["address"].startswith("D"):
            raise SystemExit("mainnet address must start with D")
        if net_name == "testnet" and not node["address"].startswith("n"):
            raise SystemExit("testnet address must start with n")


def bip32_spec_self_check() -> None:
    """BIP32 test vector 1, master key only — guards the HMAC-SHA512 split."""
    seed = bytes.fromhex("000102030405060708090a0b0c0d0e0f")
    master = HDNode.master(seed)
    expected_k = "e8f32e723decf4051aefac8e2c93c9c5b214313817cdb01a1494b917c8436b35"
    expected_c = "873dff81c02f525623fd1fe5167eac3a55a049de3d314bb42ee227ffed37d508"
    if master.private_key.hex() != expected_k or master.chain_code.hex() != expected_c:
        raise SystemExit("BIP32 test vector 1 master key mismatch")
    # m/0' from the same vector
    child = master.child(HARDENED + 0)
    expected_child = "edb2e14f9ee77d26dd93b4ecede8d16ed408ce149b6cd80b0715a2d911a0afea"
    if child.private_key.hex() != expected_child:
        raise SystemExit("BIP32 test vector 1 m/0' mismatch")


def main() -> int:
    wordlist = load_wordlist()
    entropy = bytes.fromhex("00000000000000000000000000000000")
    mnemonic = entropy_to_mnemonic(entropy, wordlist)
    if mnemonic != MNEMONIC:
        raise SystemExit(f"mnemonic mismatch: {mnemonic}")
    if mnemonic_to_entropy(mnemonic, wordlist).hex() != entropy.hex():
        raise SystemExit("round-trip entropy failed")

    bip32_spec_self_check()

    seed = mnemonic_to_seed(mnemonic, PASSPHRASE)
    vectors = {
        "description": (
            "Deterministic Dogecoin wallet vectors for a 12-word BIP39 mnemonic. "
            "Amounts are integer koinu (1 DOGE = 100000000 koinu)."
        ),
        "mnemonic": mnemonic,
        "passphrase": PASSPHRASE,
        "entropy_hex": entropy.hex(),
        "seed_hex": seed.hex(),
        "mainnet": account_vectors(seed, MAINNET),
        "testnet": account_vectors(seed, TESTNET),
        "constants": {
            "koinu_per_doge": 100_000_000,
            "dust_koinu": 1_000_000,
            "hard_dust_koinu": 100_000,
            "fee_koinu_per_kb": 1_000_000,
            "fee_koinu_per_byte": 1_000,
            "mainnet_p2pkh_version": "0x1e",
            "mainnet_wif_version": "0x9e",
            "testnet_p2pkh_version": "0x71",
            "testnet_wif_version": "0xf1",
            "mainnet_path": "m/44'/3'/0'/0/0",
            "testnet_path": "m/44'/1'/0'/0/0",
        },
    }

    verify_independent(vectors)

    OUT_PATH.write_text(json.dumps(vectors, indent=2) + "\n", encoding="utf-8")
    print(f"wrote {OUT_PATH}")
    print(f"mainnet address {vectors['mainnet']['address']}")
    print(f"testnet address {vectors['testnet']['address']}")
    print(f"mainnet txid    {vectors['mainnet']['signed_transaction']['txid']}")
    print(f"testnet txid    {vectors['testnet']['signed_transaction']['txid']}")
    print("independent verification passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())

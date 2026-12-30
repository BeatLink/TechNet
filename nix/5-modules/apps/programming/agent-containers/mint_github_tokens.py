"""Renews the GitHub tokens of a coding agent's container: mint_github_tokens.py <settings.json>

Runs as root on the host. Trades the GitHub App's key for one token per installation, each in a file named after the account it is for. The
container has the folder mounted, so files are replaced inside it and the folder itself stays. No message holds a token or a private entry's name.
"""

import base64
import http.client
import json
import os
import re
import subprocess
import sys
import time
from pathlib import Path

from prepare_container import Refused, lines_of_owner, warn

GITHUB = "api.github.com"
REQUEST_TIMEOUT_IN_SECONDS = 10
# The container waits for this program when it starts, so the attempts have to end.
PAUSES_IN_SECONDS = (0, 2, 5, 15, 30)
LAST_ROUND_AFTER_SECONDS = 90
# Answers that another attempt would not change.
FINAL_ANSWERS = {403, 404, 422}
# GitHub's tokens last 60 minutes, and the next run may be 30 minutes away.
OLDEST_TOKEN_IN_SECONDS = 55 * 60

OWNER_NAME = re.compile(r"[A-Za-z0-9][A-Za-z0-9-]{0,38}")
INSTALLATION_NUMBER = re.compile(r"[1-9][0-9]{0,18}")
TOKEN = re.compile(r"[!-~]+")


# Entries ############################################################################################################################################


def read_private_entries(path, uid, public_owners):
    """Reads `owner number` lines, and returns the usable entries, every owner named, and whether each line was usable."""
    entries, owners, all_usable = {}, set(), True
    for number, line in enumerate(lines_of_owner(path, uid), start=1):
        fields = line.split()
        if not fields or fields[0].startswith("#"):
            continue
        label = f"line {number} of {path}"
        owner = fields[0].lower() if OWNER_NAME.fullmatch(fields[0]) else None
        if owner is None or len(fields) != 2 or not INSTALLATION_NUMBER.fullmatch(fields[1]):
            warn(f"skipped, {label}: it is not an account's name and an installation number")
            all_usable = False
        elif owner in public_owners or owner in entries:
            warn(f"skipped, {label}: its account is already listed")
            all_usable = False
        else:
            entries[owner] = (int(fields[1]), label)
        if owner:
            owners.add(owner)
    return entries, owners, all_usable


# GitHub #############################################################################################################################################


def encode(content):
    """Encodes bytes the way a JSON web token wants them."""
    return base64.urlsafe_b64encode(content).rstrip(b"=")


def sign_request(app_id, key_file):
    """Makes the short-lived proof that a request comes from the GitHub App."""
    now = int(time.time())
    header = {"alg": "RS256", "typ": "JWT"}
    claims = {"iat": now - 60, "exp": now + 540, "iss": str(app_id)}
    content = b".".join(encode(json.dumps(part).encode()) for part in (header, claims))
    try:
        signed = subprocess.run(["openssl", "dgst", "-sha256", "-binary", "-sign", key_file], input=content, stdout=subprocess.PIPE, check=True)
    except subprocess.CalledProcessError:
        raise Refused("the GitHub App's key could not sign") from None
    return (content + b"." + encode(signed.stdout)).decode()


def request_token(proof, installation):
    """Asks GitHub for a token of one installation."""
    connection = http.client.HTTPSConnection(GITHUB, timeout=REQUEST_TIMEOUT_IN_SECONDS)
    headers = {"Authorization": f"Bearer {proof}", "Accept": "application/vnd.github+json", "User-Agent": "agent-containers"}
    try:
        connection.request("POST", f"/app/installations/{installation}/access_tokens", headers=headers)
        response = connection.getresponse()
        content = response.read()
    finally:
        connection.close()
    if response.status in FINAL_ANSWERS:
        raise Refused(f"GitHub refused it with status {response.status}")
    if response.status != 201:
        raise OSError(f"GitHub answered with status {response.status}")
    answer = json.loads(content)
    token = answer.get("token") if isinstance(answer, dict) else None
    if not isinstance(token, str) or not TOKEN.fullmatch(token):
        raise OSError("GitHub's answer holds no token")
    return token


# Files ##############################################################################################################################################


def write_token(folder, owner, token):
    """Puts a token in place in one step, so that a reader never finds half of one."""
    unfinished = folder / f".{owner}"
    unfinished.write_text(f"{token}\n", encoding="utf-8")
    unfinished.chmod(0o444)
    unfinished.replace(folder / owner)


def remove_old_tokens(folder, listed_owners):
    """Removes the tokens that are about to expire, and those of accounts no longer listed when the whole list is known."""
    for path in folder.iterdir():
        is_listed = listed_owners is None or path.name in listed_owners
        if not is_listed or time.time() - path.stat().st_mtime >= OLDEST_TOKEN_IN_SECONDS:
            path.unlink()


# Run ################################################################################################################################################


def mint_all(settings, key_file, entries):
    """Requests a token for every entry, in rounds so that a failing one holds up no other, and returns whether all came."""
    folder, started = Path(settings["folder"]), time.monotonic()
    waiting, problems = dict(entries), {}
    for pause in PAUSES_IN_SECONDS:
        if not waiting or time.monotonic() - started > LAST_ROUND_AFTER_SECONDS:
            break
        time.sleep(pause)
        for owner, (installation, _) in list(waiting.items()):
            try:
                write_token(folder, owner, request_token(sign_request(settings["appId"], key_file), installation))
                del waiting[owner]
                problems.pop(owner, None)
            except Refused as problem:
                del waiting[owner]
                problems[owner] = problem
            except (OSError, ValueError, http.client.HTTPException) as problem:
                problems[owner] = problem
    for owner, problem in problems.items():
        # The full text of a system error can name the token's file, and with it a private account.
        warn(f"no new token, {entries[owner][1]}: {getattr(problem, 'strerror', None) or problem}")
    return not problems


def renew(settings, key_file):
    """Renews every token, and returns whether nothing went wrong."""
    folder, private_file = Path(settings["folder"]), settings["privateInstallationsFile"]
    folder.mkdir(mode=0o755, parents=True, exist_ok=True)
    entries = {owner.lower(): (installation, owner) for owner, installation in settings["installations"].items()}
    listed_owners, all_usable = set(entries), True
    try:
        private_entries, private_owners, all_usable = read_private_entries(private_file, settings["owner"]["uid"], set(entries))
        entries |= private_entries
        listed_owners |= private_owners
    except FileNotFoundError:
        pass
    except (OSError, Refused, UnicodeDecodeError) as error:
        warn(f"skipped, {private_file}: {error}")
        listed_owners, all_usable = None, False
    all_minted = mint_all(settings, key_file, entries)
    remove_old_tokens(folder, listed_owners)
    return all_usable and all_minted


def main():
    settings = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
    if not renew(settings, Path(os.environ["CREDENTIALS_DIRECTORY"]) / "key"):
        sys.exit("At least one token was not renewed")


if __name__ == "__main__":
    main()

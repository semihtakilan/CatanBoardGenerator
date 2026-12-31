#!/usr/bin/env python3
"""Two signed-in accounts against a real project: sign-in, the party's rows over the
public API, and photos through the storage service. What `run.sh` cannot reach.

    SUPABASE_URL=https://<ref>.supabase.co SUPABASE_KEY=<publishable key> \\
    CHECK_PASSWORD=<the password given in live_accounts.sql> Server/supabase/tests/live.py

Needs the two accounts of `live_accounts.sql`. Both delete themselves at the end, and
the photos go with them: run the file again before the next check. Never against the
project people use."""
import hashlib, json, os, sys, urllib.error, urllib.request
from datetime import datetime, timezone

URL, KEY, PASSWORD = (os.environ.get(name, "").rstrip("/") for name in ("SUPABASE_URL", "SUPABASE_KEY", "CHECK_PASSWORD"))
if not (URL and KEY and PASSWORD): sys.exit(__doc__)
A, B = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa", "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
passed, failed = 0, []


def call(method, path, token=None, body=None, raw=None, content_type="application/json", prefer=None):
    headers = {"apikey": KEY}
    if token: headers["Authorization"] = "Bearer " + token
    if prefer: headers["Prefer"] = prefer
    data = raw if raw is not None else (json.dumps(body).encode() if body is not None else None)
    if data is not None: headers["Content-Type"] = content_type
    request = urllib.request.Request(URL + path, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(request, timeout=30) as answer:
            status, content = answer.status, answer.read()
    except urllib.error.HTTPError as error:
        status, content = error.code, error.read()
    try:
        return status, json.loads(content) if content else None
    except ValueError:
        return status, content


def check(holds, what, seen=None):
    global passed
    if holds:
        passed += 1; print("  ok  " + what)
    else:
        failed.append(what); print("  FAILED  " + what + ("  <- " + str(seen)[:300] if seen is not None else ""))


def sign_in(email, password):
    status, answer = call("POST", "/auth/v1/token?grant_type=password", body={"email": email, "password": password})
    return status, (answer or {}).get("access_token"), (answer or {}).get("user", {}).get("id")


now = datetime.now(timezone.utc).isoformat()
rep = "return=representation"
pw_a = pw_b = PASSWORD

print("== signing in")
status, a, sub = sign_in("check-a@example.com", pw_a)
check(status == 200 and sub == A, "The first account signs in", (status, sub))
status, b, sub = sign_in("check-b@example.com", pw_b)
check(status == 200 and sub == B, "The second account signs in", (status, sub))
if not (a and b): sys.exit("No session: nothing else can be checked")

party = None
uploaded = []
try:
    print("== profiles and the party")
    status, answer = call("POST", "/rest/v1/profiles", a, {"id": A, "name": "Ada"}, prefer=rep)
    check(status == 201, "A profile is made by its owner", (status, answer))
    status, answer = call("POST", "/rest/v1/profiles", b, {"id": A, "name": "Not Ada"}, prefer=rep)
    check(status in (401, 403, 409), "Nobody makes someone else's profile", (status, answer))
    status, answer = call("POST", "/rest/v1/profiles", b, {"id": B, "name": "Bora"}, prefer=rep)
    check(status == 201, "The second profile is made", (status, answer))
    status, answer = call("GET", "/rest/v1/profiles?select=id", b)
    check(status == 200 and [row["id"] for row in answer] == [B], "Only one's own profile is seen", (status, answer))

    status, answer = call("POST", "/rest/v1/rpc/create_party", a, {"title": "  Friday night  "})
    check(status == 200 and answer.get("title") == "Friday night", "A party is founded, its title tidied", (status, answer))
    party, invite = answer["id"], answer["invite"]

    status, answer = call("GET", "/rest/v1/parties?select=id", b)
    check(status == 200 and answer == [], "A stranger sees no party", (status, answer))
    status, answer = call("POST", "/rest/v1/rpc/changes", b, {"party": party, "since": 0})
    check(status == 200 and answer is None, "A stranger is told nothing of its changes", (status, answer))
    status, answer = call("POST", "/rest/v1/players", b, {"party_id": party, "id": "player-sneak", "name": "Sneak", "created_at": now}, prefer=rep)
    check(status in (401, 403), "A stranger adds no player", (status, answer))

    print("== rows")
    status, answer = call("POST", "/rest/v1/players", a, [
        {"party_id": party, "id": "player-ada", "profile_id": A, "name": "Ada", "created_at": now},
        {"party_id": party, "id": "player-guest", "profile_id": None, "name": "Guest", "created_at": now}], prefer=rep)
    check(status == 201 and sorted(row["seq"] for row in answer) == [1, 2], "Players are added and numbered", (status, answer))

    # The service looks at what a file says it is and how big it is, not inside it.
    full, thumb, jpeg = os.urandom(75_000), os.urandom(12_000), os.urandom(180_000)
    name = lambda data, ext: hashlib.sha256(data).hexdigest()[:32] + "." + ext
    full_name, thumb_name, jpeg_name = name(full, "heic"), name(thumb, "heic"), name(jpeg, "jpg")

    status, answer = call("POST", "/rest/v1/memories", a, {
        "party_id": party, "id": "memory-ada", "author_id": A, "author_name": "Ada", "date": now, "winner": "Ada",
        "winner_id": "player-ada", "players": ["Ada", "Guest"], "player_ids": ["player-ada", "player-guest"],
        "title": "A long night", "photo": full_name, "thumb": thumb_name,
        "scores": {"players": ["Ada", "Guest"], "rounds": [[10, 7]]}, "created_at": now}, prefer=rep)
    check(status == 201 and answer[0]["seq"] == 3, "A memory is added and takes the next number", (status, answer))

    print("== photos")
    for data, file, kind in ((full, full_name, "image/heic"), (thumb, thumb_name, "image/heic"), (jpeg, jpeg_name, "image/jpeg")):
        status, answer = call("POST", f"/storage/v1/object/party/{party}/{file}", a, raw=data, content_type=kind)
        check(status == 200, f"A member adds a photo ({kind}, {len(data)} bytes)", (status, answer))
        if status == 200: uploaded.append(file)
    status, answer = call("POST", f"/storage/v1/object/party/{party}/{full_name}", a, raw=full, content_type="image/heic")
    check(status in (400, 409), "The same photo is not kept twice", (status, answer))
    status, answer = call("POST", f"/storage/v1/object/party/{party}/big.jpg", a, raw=os.urandom(1_200_000), content_type="image/jpeg")
    check(status in (400, 413), "A file over the limit is refused", (status, answer))
    if status == 200: uploaded.append("big.jpg")
    status, answer = call("POST", f"/storage/v1/object/party/{party}/note.txt", a, raw=b"hello", content_type="text/plain")
    check(status in (400, 415), "A file that is no photo is refused", (status, answer))
    if status == 200: uploaded.append("note.txt")
    status, answer = call("POST", "/storage/v1/object/party/loose.jpg", a, raw=jpeg, content_type="image/jpeg")
    check(status in (400, 403), "No photo outside a party's folder", (status, answer))
    status, answer = call("POST", f"/storage/v1/object/party/{party}/sneak.jpg", b, raw=jpeg, content_type="image/jpeg")
    check(status in (400, 403), "A stranger adds no photo", (status, answer))
    status, answer = call("GET", f"/storage/v1/object/authenticated/party/{party}/{full_name}", b)
    check(status in (400, 404), "A stranger reads no photo", (status, str(answer)[:120]))
    status, answer = call("GET", f"/storage/v1/object/public/party/{party}/{full_name}")
    check(status in (400, 404), "No photo is public", (status, str(answer)[:120]))
    status, answer = call("POST", "/storage/v1/object/list/party", b, {"prefix": party + "/"})
    check(status == 200 and answer == [], "A stranger's list of the folder is empty", (status, answer))

    print("== joining")
    status, answer = call("POST", "/rest/v1/rpc/join_party", b, {"token": "not-the-link"})
    check(status >= 400, "A wrong link lets nobody in", (status, answer))
    status, answer = call("POST", "/rest/v1/rpc/join_party", b, {"token": invite})
    check(status == 200 and answer.get("id") == party, "The link lets someone in", (status, answer))
    status, answer = call("GET", f"/rest/v1/players?party_id=eq.{party}&select=id,seq&order=seq", b)
    check(status == 200 and [row["id"] for row in answer] == ["player-ada", "player-guest"], "A member sees the roster", (status, answer))
    guest_seq = answer[1]["seq"] if status == 200 and len(answer) > 1 else 0
    status, answer = call("GET", f"/storage/v1/object/authenticated/party/{party}/{full_name}", b)
    check(status == 200 and answer == full, "A member reads a photo, byte for byte", (status, str(answer)[:120]))
    status, answer = call("POST", "/storage/v1/object/list/party", b, {"prefix": party + "/"})
    check(status == 200 and sorted(row["name"] for row in answer) == sorted(uploaded), "A member lists the folder", (status, answer))

    status, answer = call("PATCH", f"/rest/v1/memories?party_id=eq.{party}&id=eq.memory-ada", b, {"title": "Hacked"}, prefer=rep)
    check(status == 200 and answer == [], "Nobody changes another member's memory", (status, answer))
    status, answer = call("PATCH", f"/rest/v1/players?party_id=eq.{party}&id=eq.player-ada", b, {"name": "Hacked"}, prefer=rep)
    check(status == 200 and answer == [], "Nobody changes another member's player", (status, answer))
    status, answer = call("PATCH", f"/rest/v1/players?party_id=eq.{party}&id=eq.player-guest", b, {"profile_id": B, "name": "Bora"}, prefer=rep)
    check(status == 200 and len(answer) == 1 and answer[0]["seq"] == 4, "A newcomer takes a guest as their own", (status, answer))
    status, answer = call("PATCH", f"/rest/v1/players?party_id=eq.{party}&id=eq.player-guest&seq=eq.{guest_seq}", b, {"name": "Stale"}, prefer=rep)
    check(status == 200 and answer == [], "A change made on an older version changes nothing", (status, answer))
    status, answer = call("POST", "/rest/v1/memories", b, {"party_id": party, "id": "memory-fake", "author_id": A, "date": now, "winner": "Ada", "created_at": now}, prefer=rep)
    check(status in (401, 403), "Nobody adds a memory in another member's name", (status, answer))
    status, answer = call("POST", "/rest/v1/comments", b, {"party_id": party, "id": "comment-bora", "memory_id": "memory-ada", "author_id": B, "author_name": "Bora", "text": "Well played", "created_at": now}, prefer=rep)
    check(status == 201 and answer[0]["seq"] == 5, "A member comments", (status, answer))
    status, answer = call("DELETE", f"/rest/v1/memories?party_id=eq.{party}", b)
    check(status in (401, 403), "No phone deletes a row", (status, answer))

    print("== the run of changes")
    status, answer = call("POST", "/rest/v1/rpc/changes", b, {"party": party, "since": 0})
    check(status == 200 and answer["seq"] == 5 and answer["upto"] == 5 and len(answer["players"]) == 2
          and len(answer["memories"]) == 1 and len(answer["comments"]) == 1, "Everything since the start", (status, answer))
    status, answer = call("POST", "/rest/v1/rpc/changes", a, {"party": party, "since": 3})
    check(status == 200 and [row["id"] for row in answer["players"]] == ["player-guest"] and answer["memories"] == []
          and [row["id"] for row in answer["comments"]] == ["comment-bora"], "Only what changed since a number", (status, answer))

    print("== removing")
    status, answer = call("PATCH", f"/rest/v1/memories?party_id=eq.{party}&id=eq.memory-ada", a, {"deleted_at": now}, prefer=rep)
    check(status == 200 and len(answer) == 1 and answer[0]["title"] == "" and answer[0]["photo"] is None, "Its author removes a memory; an empty shell stays", (status, answer))
    status, answer = call("GET", f"/rest/v1/comments?party_id=eq.{party}&select=id,text,deleted_at", b)
    check(status == 200 and len(answer) == 1 and answer[0]["text"] == "" and answer[0]["deleted_at"], "Its comments go with it", (status, answer))
    status, answer = call("DELETE", f"/storage/v1/object/party/{party}/{jpeg_name}", b)
    check(status != 200, "Nobody removes another member's photo", (status, answer))
    status, answer = call("POST", "/storage/v1/object/list/party", a, {"prefix": party + "/"})
    check(status == 200 and jpeg_name in [row["name"] for row in answer], "It is still there", (status, answer))
    mine, other = thumb + b"one", thumb + b"two"
    for data in (mine, other):
        status, answer = call("POST", f"/storage/v1/object/party/{party}/{name(data, 'heic')}", b, raw=data, content_type="image/heic")
        check(status == 200, "The newcomer adds a photo", (status, answer))
        if status == 200: uploaded.append(name(data, "heic"))
    status, answer = call("DELETE", f"/storage/v1/object/party/{party}/{name(mine, 'heic')}", b)
    check(status == 200, "Whoever added a photo removes it", (status, answer))
    if status == 200: uploaded.remove(name(mine, "heic"))
    status, answer = call("DELETE", f"/storage/v1/object/party/{party}/{name(other, 'heic')}", a)
    check(status == 200, "The founder removes any photo of the party", (status, answer))
    if status == 200: uploaded.remove(name(other, "heic"))
finally:
    print("== cleaning up")
    for file in list(uploaded):
        status, answer = call("DELETE", f"/storage/v1/object/party/{party}/{file}", a)
        check(status == 200, "The photo is removed: " + file, (status, answer))
    if party:
        status, answer = call("POST", "/storage/v1/object/list/party", a, {"prefix": party + "/"})
        check(status == 200 and answer == [], "The party's folder is empty", (status, answer))
    status, answer = call("POST", "/rest/v1/rpc/delete_account", b, {})
    check(status in (200, 204), "The second account deletes itself", (status, answer))
    status, _, _ = sign_in("check-b@example.com", pw_b)
    check(status == 400, "A deleted account no longer signs in", status)
    if party:
        status, answer = call("GET", f"/rest/v1/players?party_id=eq.{party}&id=eq.player-guest&select=profile_id,name", a)
        check(status == 200 and answer == [{"profile_id": None, "name": "Bora"}], "Its player stays as a guest", (status, answer))
    status, answer = call("POST", "/rest/v1/rpc/delete_account", a, {})
    check(status in (200, 204), "The founder's account deletes itself", (status, answer))
    status, answer = call("GET", "/rest/v1/parties?select=id", a)
    check(status in (200, 401, 403) and not (status == 200 and answer), "Its party is closed", (status, answer))

print(f"\n{passed} passed, {len(failed)} failed")
for what in failed: print("  FAILED  " + what)
sys.exit(1 if failed else 0)

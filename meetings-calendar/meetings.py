from __future__ import print_function
import argparse
from datetime import datetime as dt, timedelta, timezone as tz
from re import findall
from dateutil.parser import parse
from time_format import time_till
import time
import os.path
import signal
import subprocess
import webbrowser
from json import loads, dump

from google.auth.exceptions import RefreshError
from google.auth.transport.requests import Request
from google.oauth2.credentials import Credentials
from google_auth_oauthlib.flow import InstalledAppFlow
from googleapiclient.discovery import build
from googleapiclient.errors import HttpError

parser = argparse.ArgumentParser()
parser.add_argument("-d", "--debug", help="print api result to a file", action="store_true")
parser.add_argument("-a", "--auth", help="sign in a new user with 'new', or reauthorize the user saved in TOKEN_PATH", metavar="new|TOKEN_PATH")
parser.add_argument("-c", "--calendar-list", help="cache the calendars of ACCOUNT, or of every account", nargs="?", const="", metavar="ACCOUNT")
args = parser.parse_args()

# If modifying these scopes, delete the file token.json.
SCOPES = [
    "https://www.googleapis.com/auth/calendar.readonly",
    "https://www.googleapis.com/auth/userinfo.profile",
    "https://www.googleapis.com/auth/userinfo.email",
    "openid",
]

# google calendar puts urls all over calendar events so this function hopefully checks for all of them
MEETING_PATTERNS = {
        r"http[s]?://(?:[a-zA-Z0-9-]+\.)?zoom\.us/j(?:[a-zA-Z0-9$-_@.&+!*(),]|(?:%[0-9a-fA-F][0-9a-fA-F]))+": "./icons/zoom.png",
        r"https://meet\.google\.com\/(?:[a-z]|[0-9]|[-])+": "./icons/meet.png",
        r"https://app.slack.com/huddle/[a-zA-Z0-9]*/[a-zA-Z0-9]*": "./icons/slack.png",
        r"<?https://teams\.microsoft\.com/l/meetup-join/[a-zA-Z0-9\-\._~:/?#\[\]@!$&'()*+,;=%]+>?": "./icons/teams.png",
        r"<?https://teams\.microsoft\.com/[a-zA-Z0-9\-\._~:/?#\[\]@!$&'()*+,;=%]+>?": "./icons/teams.png",
        r"(?i).*Microsoft Teams.*": "./icons/teams.png",
        r"(?i).*Flight.*": "./icons/flight.png",
        r"<?https://[a-zA-Z0-9\-\._~:/?#\[\]@!$&'()*+,;=%]+>?": "./icons/website.png",
    }

TIME_FORMAT = "%a %B %-d %-I:%M"
ENCODE_FORMAT = "%Y-%m-%dT%H:%M:%S"

def register_user(login_hint=None):
    """
    Run the browser sign in flow. login_hint preselects the account to reauthorize.
    """
    if not os.path.exists("credentials.json"):
        exit("credentials.json not found, please follow the instructions in the README to create it")

    flow = InstalledAppFlow.from_client_secrets_file("credentials.json", SCOPES)
    # prompt=consent makes google send a refresh token even for an account that already granted access
    options = {"prompt": "consent"}
    if login_hint:
        options["login_hint"] = login_hint
    # python's default macOS opener goes through osascript, which silently fails when alfred runs the script
    webbrowser.register("macos-open", None, webbrowser.GenericBrowser(["/usr/bin/open", "%s"]))
    creds = flow.run_local_server(
        port=0,
        timeout_seconds=300,
        browser="macos-open",
        authorization_prompt_message="Sign in at: {url}",
        **options,
    )

    if not creds.refresh_token:
        print("Warning: No refresh token received during registration")

    return creds


def token_paths():
    """
    Token files saved by login, skipping anything else in the folder like .DS_Store
    """
    if not os.path.exists("tokens"):
        return []
    return sorted(os.path.join("tokens", name) for name in os.listdir("tokens") if name.endswith(".json"))


def token_account(token_path):
    """
    The account email saved in a token file, or None if it can't be read
    """
    try:
        with open(token_path) as token:
            return loads(token.read()).get("account")
    except (OSError, ValueError):
        return None


def account_email(creds):
    """
    The email of the google account the credentials belong to
    """
    return build("oauth2", "v2", credentials=creds).userinfo().get().execute().get("email")


def save_token(creds, email, token_path):
    """
    Save credentials with the account email and return them reloaded so they carry the account
    """
    token_data = loads(creds.to_json())
    if not token_data.get("refresh_token"):
        print("Warning: No refresh token in new credentials")
    token_data["account"] = email

    os.makedirs("tokens", exist_ok=True)
    with open(token_path, "w") as token:
        dump(token_data, token, indent=2)
    print(f"Successfully saved new token for {email} to {token_path}")
    return Credentials.from_authorized_user_info(token_data, SCOPES)


AUTH_PID = "auth.pid"


def replace_previous_auth():
    """
    A sign in waits up to 5 minutes for the browser, so stop an earlier one that is still
    waiting instead of leaving it to hang alongside this one
    """
    try:
        with open(AUTH_PID) as f:
            pid = int(f.read())
        command = subprocess.run(["ps", "-p", str(pid), "-o", "command="], capture_output=True, text=True).stdout
        # the pid may have been reused by another process since the file was written
        if "meetings.py" in command and "--auth" in command:
            os.kill(pid, signal.SIGTERM)
    except (OSError, ValueError):
        pass
    with open(AUTH_PID, "w") as f:
        f.write(str(os.getpid()))


def authorize(target):
    """
    Sign in a new user ("new") or reauthorize the user saved in the target token file
    """
    replace_previous_auth()
    # exit normally when a newer sign in stops this one so the finally below cleans up the pid file
    signal.signal(signal.SIGTERM, lambda *_: exit(1))
    try:
        authorize_account(target)
    finally:
        try:
            with open(AUTH_PID) as f:
                if int(f.read()) == os.getpid():
                    os.remove(AUTH_PID)
        except (OSError, ValueError):
            pass


def authorize_account(target):
    account = None if target == "new" else token_account(target)
    creds = register_user(login_hint=account)
    email = account_email(creds)

    if account and email != account:
        # a different account was picked in the browser, so add it rather than overwrite this one
        print(f"Signed in as {email} instead of {account}, keeping {target}")
        target = "new"
    if target == "new":
        # signing in to an account that is already registered replaces its token instead of adding a duplicate
        existing = next((path for path in token_paths() if token_account(path) == email), None)
        target = existing or os.path.join("tokens", f"{email}.json")

    save_token(creds, email, target)


def mark_needs_reauth(token_path):
    """
    Flag a token whose refresh failed so the users list (mcu) shows it needs reauthorizing
    """
    try:
        with open(token_path) as token:
            token_data = loads(token.read())
        token_data["needs_reauth"] = True
        with open(token_path, "w") as token:
            dump(token_data, token, indent=2)
    except (OSError, ValueError) as e:
        print(f"Error marking {token_path} for reauth: {e}")


def login(token_path):
    """
    Login a user from a token file, refreshing its access token. This runs in the background,
    so it never opens a browser: an account that can't refresh raises SignInExpired and is
    flagged to be reauthorized from mcu.
    """
    try:
        creds = Credentials.from_authorized_user_file(token_path, SCOPES)
    except Exception as e:
        print(f"Error loading credentials from {token_path}: {e}")
        raise SignInExpired() from e

    if creds.valid:
        return creds

    try:
        creds.refresh(Request())
    except RefreshError as e:
        # google refused the refresh token: revoked, or expired (7 days for an app still in testing)
        print(f"Error refreshing credentials from {token_path}: {e}")
        mark_needs_reauth(token_path)
        raise SignInExpired() from e
    # anything else, like being offline, propagates without flagging the account

    return save_token(creds, creds.account or account_email(creds), token_path)


class SignInExpired(Exception):
    """
    An account's saved sign in no longer works and has to be reauthorized from mcu
    """


# The calendars picked in mcc for each account, {account: [calendar keys]}. An account that
# isn't listed shows only its main calendar. The main calendar's key is "primary".
CALENDARS = "calendars.json"
# Each account's calendars as google lists them, cached for mcc and for calendar names,
# {account: {"calendars": [{key, name, access, upcoming}]}}
CALENDAR_LIST = "calendar_list.json"


def read_json(path, default):
    try:
        with open(path) as f:
            return loads(f.read())
    except (OSError, ValueError):
        return default


def write_json(path, data):
    tmp_path = f"{path}.tmp.{os.getpid()}"
    with open(tmp_path, "w") as f:
        dump(data, f, indent=2)
    os.replace(tmp_path, path)


def selected_calendars(account):
    """
    The keys of the calendars to show for an account, its main calendar first
    """
    keys = read_json(CALENDARS, {}).get(account, ["primary"])
    return sorted(keys, key=lambda key: key != "primary")


def calendar_names(account):
    """
    {calendar key: name} for an account, from the cached calendar list
    """
    calendars = read_json(CALENDAR_LIST, {}).get(account, {}).get("calendars", [])
    return {calendar["key"]: calendar["name"] for calendar in calendars}


DAYS_AHEAD = 14
MAX_EVENTS = 40
# google takes at most 50 calls in one batch
BATCH_LIMIT = 50


def upcoming_events(service, keys, **options):
    """
    List the next DAYS_AHEAD days of events of each calendar in keys, batching the
    calls into as few requests as google allows. Returns (key, response, error) per
    calendar, in the order of keys.
    """
    now = dt.now(tz.utc)
    responses = {}
    for first in range(0, len(keys), BATCH_LIMIT):
        batch = service.new_batch_http_request(
            callback=lambda request_id, response, error: responses.__setitem__(request_id, (response, error))
        )
        for index in range(first, min(first + BATCH_LIMIT, len(keys))):
            batch.add(
                service.events().list(
                    calendarId=keys[index],
                    timeMin=now.isoformat(),
                    timeMax=(now + timedelta(days=DAYS_AHEAD)).isoformat(),
                    maxResults=MAX_EVENTS,
                    singleEvents=True,
                    orderBy="startTime",
                    **options,
                ),
                request_id=str(index),
            )
        batch.execute()
    return [(key, *responses.get(str(index), (None, Exception("no response")))) for index, key in enumerate(keys)]


def fetch_calendar_list(token_path):
    """
    Save an account's calendars to the calendar list cache, with how many events each
    has coming up so mcc can point out the empty ones
    """
    credentials = login(token_path)
    service = build("calendar", "v3", credentials=credentials)
    entries, page_token = [], None
    while True:
        page = service.calendarList().list(pageToken=page_token).execute()
        entries.extend(page.get("items", []))
        page_token = page.get("nextPageToken")
        if not page_token:
            break

    calendars = [
        {
            "key": "primary" if entry.get("primary") else entry["id"],
            "name": entry.get("summaryOverride") or entry.get("summary") or entry["id"],
            "access": entry.get("accessRole", ""),
        }
        for entry in entries
    ]
    calendars.sort(key=lambda calendar: (calendar["key"] != "primary", calendar["name"].lower()))

    # only the ids are needed to count, so ask for nothing else. A calendar that fails gets
    # no count rather than looking empty.
    counts = upcoming_events(service, [calendar["key"] for calendar in calendars], fields="items(id)")
    for calendar, (_, response, error) in zip(calendars, counts):
        calendar["upcoming"] = None if error else len(response.get("items", []))

    calendar_list = read_json(CALENDAR_LIST, {})
    calendar_list[credentials.account] = {"calendars": calendars}
    write_json(CALENDAR_LIST, calendar_list)


def refresh_calendar_lists(account=None):
    """
    Refresh the cached calendar list of one account, or of all of them
    """
    for token_path in token_paths():
        if account and token_account(token_path) != account:
            continue
        try:
            fetch_calendar_list(token_path)
        except Exception as error:
            print(f"Error fetching calendars for {token_path}: {error}")


def event_key(event):
    """
    The same meeting has a different event id in each calendar it is on, but the same
    iCalUID. Recurring meetings share one iCalUID, so the start tells occurrences apart.
    """
    start = event["start"].get("dateTime", event["start"].get("date"))
    return (event.get("iCalUID") or event["id"], start)


def fetch_account_events(token_path):
    """
    Get the events of an account's chosen calendars for the next 14 days, in one batched
    request. A meeting on more than one calendar is kept once, preferring the main calendar.
    Returns the events and the keys of the calendars that failed to load.
    """
    credentials = login(token_path)
    account = credentials.account
    service = build("calendar", "v3", credentials=credentials)
    names = calendar_names(account)
    events, seen, failures = [], set(), []
    for key, response, error in upcoming_events(service, selected_calendars(account)):
        if error:
            if isinstance(error, HttpError) and error.resp.status == 401:
                raise SignInExpired() from error
            print(f"Error fetching events for {account} calendar {key}: {error}")
            failures.append(key)
            continue
        for event in response.get("items", []):
            if event_key(event) in seen:
                continue
            seen.add(event_key(event))
            event["email"] = account
            event["calendar"] = key
            event["calendar_name"] = names.get(key) or response.get("summary") or key
            events.append(event)
    return events, failures


def fetch_events():
    """
    Get the upcoming events of every account. Whatever fails is returned in failures
    instead of stopping the rest: a whole account, with calendar None, or one calendar.
    """
    events = []
    failures = []
    for token_path in token_paths():
        account = token_account(token_path) or token_path
        try:
            account_events, calendar_failures = fetch_account_events(token_path)
        except SignInExpired:
            failures.append({"account": account, "calendar": None, "expired": True})
            continue
        except Exception as error:
            print(f"Error fetching events for {account}: {error}")
            failures.append({"account": account, "calendar": None, "expired": False})
            continue
        events.extend(account_events)
        failures.extend({"account": account, "calendar": key, "expired": False} for key in calendar_failures)

    events.sort(key=by_datetime)
    return events, failures


def by_datetime(event):
    stime = parse(event["start"].get("dateTime", event["start"].get("date")))
    return time.mktime(stime.timetuple())


def find_meeting_url(*args):
    """
    Find the meeting url in multiple event fields
    """
    for pattern, icon in MEETING_PATTERNS.items():
        matches = findall(pattern, " ".join(args))
        if matches:
            return (matches[0].strip('<>').strip(), icon)

    return (False, "./icons/cal.png")


def get_times(event, key):
    """
    Get the start and end times of an event
    """
    parsed_time = parse(event[key].get("dateTime", event[key].get("date")))
    # times come in the calendar's own zone, UTC for some imported calendars, so show them in ours.
    # All-day events have a date without a zone and stay as they are.
    if parsed_time.tzinfo:
        parsed_time = parsed_time.astimezone()
    formatted_time = dt.strftime(parsed_time, format=ENCODE_FORMAT)
    display_time = dt.strftime(parsed_time, format=TIME_FORMAT)
    return (formatted_time, display_time, parsed_time)


def safe_get(data, keys, default=""):
    """
    Get a value from a nested dictionary or list
    """
    for key in keys:
        if isinstance(data, list):
            try:
                data = data[key]
            except IndexError:
                data = default
            except KeyError:
                raise KeyError(f"Key {key} not found in {data}")
        elif isinstance(data, dict):
            data = data.get(key, default)
        else:
            return data
    return data


CALENDAR_URL = "https://calendar.google.com/calendar/r"


def event_title(event):
    """
    The event's title. Untitled events, and every event on a calendar shared as free/busy
    only, have none, so name them for whether they block the time.
    """
    if event.get("summary"):
        return event["summary"]
    return "Free" if event.get("transparency") == "transparent" else "Busy"


def format_meetings(events):
    """
    Format meetings from google calendar events. Besides Alfred's fields each item keeps
    its account and calendar, which meetings.jq strips before Alfred sees them.
    """
    meetings = []
    for event in events or []:
        (start, display_start, stime) = get_times(event, "start")
        (end, display_end, endTime) = get_times(event, "end")
        title = event_title(event)
        # free/busy only events carry no link to the event
        event_url = event.get("htmlLink") or CALENDAR_URL
        try:
            parseUrl = safe_get(event, ["conferenceData", "entryPoints", 0, "uri"])
            (url, urlImg) = find_meeting_url(
                parseUrl,
                event.get("location", ""),
                event.get("description", ""),
                event.get("summary", "")
            )
            url = url or event_url
        except KeyError:
            (url, urlImg) = ("error with link", "./icons/cal.png")

        calendar = event["calendar"]
        # meetings on the main calendar keep the uid they always had, so hidden.json still matches
        uid = f"meeting-{event['id']}-{event['email']}" + ("" if calendar == "primary" else f"-{calendar}")
        calendar_name = "" if calendar == "primary" else event["calendar_name"]

        if event.get("eventType") != "outOfOffice":
            subtitle = f"{time_till(stime, endTime)}"

            meetings.append(
                {
                    "uid": uid,
                    "arg": url,
                    "time": f"{start} - {end}",
                    "subtitle": subtitle,
                    "match": f"{title} {event['email']} {calendar_name}",
                    "icon": {"path": urlImg},
                    "title": title,
                    "account": event["email"],
                    "calendar": calendar,
                    "mods": {
                        "alt": {
                            "valid": True,
                            "icon": {"path": "./icons/cal.png"},
                            "arg": event_url,
                            "subtitle": " · ".join(filter(None, [f"go to calendar {event['email']}", calendar_name])),
                        },
                        "cmd": {"valid": True, "arg": url, "subtitle": url},
                        "ctrl": {
                            "valid": True,
                            "arg": url,
                            "subtitle": f"{display_start} - {display_end}",
                        },
                    },
                }
            )
    return meetings


def cached_meetings(account, calendar=None):
    """
    The meetings of an account, or of one of its calendars, saved in meetings.json by an
    earlier run
    """
    return [
        item
        for item in read_json("meetings.json", {}).get("items", [])
        if item.get("account") == account and calendar in (None, item.get("calendar"))
    ]


def failure_item(failure):
    """
    A warning shown at the top of mt for an account or calendar whose meetings could not
    be loaded. Actioning an expired sign in fills in mcu to reauthorize.
    """
    account = failure["account"]
    if failure["expired"]:
        title = f"⚠️ Sign in expired for {account}"
        subtitle = "showing saved meetings · press enter, then pick this account to reauthorize"
    elif failure["calendar"]:
        name = calendar_names(account).get(failure["calendar"], failure["calendar"])
        title = f"⚠️ Couldn't load {name} for {account}"
        subtitle = "showing saved meetings · retries in 5 minutes, or uncheck it in mcc"
    else:
        title = f"⚠️ Couldn't load meetings for {account}"
        subtitle = "showing saved meetings · retries in 5 minutes, or mcr to reload now"
    return {
        "uid": f"failure-{account}-{failure['calendar'] or ''}",
        "title": title,
        "subtitle": subtitle,
        "valid": False,
        "autocomplete": "mcu " if failure["expired"] else "",
        "match": f"sign in reauthorize error {account}",
        "icon": {"path": "./icons/cal.png"},
    }


def with_failures(meetings, failures):
    """
    Put a warning for each failure on top and keep the last saved meetings of what failed,
    so a failed refresh does not empty the list
    """
    kept = [item for failure in failures for item in cached_meetings(failure["account"], failure["calendar"])]
    warnings = [failure_item(failure) for failure in failures]
    return warnings + sorted(meetings + kept, key=lambda item: item["time"])


def write_to_json(meetings, stale=False):
    """
    Write the meetings to a json file. A stale write saves them with cache_time 0, so
    the next mt fetches again.
    """
    cache_time = 0 if stale else dt.now(tz.utc).timestamp()
    write_json("meetings.json", {"variables": {"cache_time": cache_time}, "items": meetings})


if __name__ == "__main__":
    if args.auth:
        authorize(args.auth)
    elif args.calendar_list is not None:
        refresh_calendar_lists(args.calendar_list or None)
    else:
        selection = read_json(CALENDARS, {})
        events, failures = fetch_events()
        meetings = with_failures(format_meetings(events), failures)
        # a calendar toggled in mcc while this ran marks the cache stale, but this write would
        # replace that mark with results from the old selection, so keep the cache stale instead
        write_to_json(meetings, stale=read_json(CALENDARS, {}) != selection)

        if args.debug:
            with open("debug_cal.json", "w") as outfile:
                dump({"items": events}, outfile, indent=4)

# pass-rofi: pick a password-store entry with rofi, then type or copy it.
#
# Replaces the unmaintained rofi-pass. Packaged by ./default.nix with
# writeShellApplication, which supplies the shebang, `set -euo pipefail`
# and PATH.
#
# Entry format (same as rofi-pass):
#   <password>
#   login: <username>
#   url: <url>
#   autotype: login :tab pass :enter     (optional)
#
# Autotype words: a field name, `user`, `pass`, `:tab`, `:space`, `:enter`,
# `:delay` (1s pause) and `:otp` (needs the pass-otp extension).
# Without an autotype field the sequence is "user :tab pass".

USER_FIELD=login
URL_FIELD=url
AUTOTYPE_FIELD=autotype
DEFAULT_AUTOTYPE="user :tab pass"

store=${PASSWORD_STORE_DIR:-$HOME/.password-store}

entry=
password=
username=
declare -A fields=()

notify() {
  notify-send --app-name=pass-rofi "pass-rofi" "$1"
}

die() {
  notify-send --app-name=pass-rofi --urgency=critical "pass-rofi" "$1"
  exit 1
}

list_entries() {
  find -L "$store" -name .git -prune -o -type f -name '*.gpg' -printf '%P\n' \
    | sed 's/\.gpg$//' \
    | sort
}

# Decrypt $entry into $password, $username and $fields.
load_entry() {
  local content line key
  content=$(pass show "$entry") || die "Could not decrypt $entry"
  password=${content%%$'\n'*}

  if [[ $content == *$'\n'* ]]; then
    while IFS= read -r line; do
      if [[ $line =~ ^([A-Za-z0-9_-]+):[[:space:]]*(.*)$ ]]; then
        key=${BASH_REMATCH[1]}
        # first occurrence of a field wins
        [[ -n ${fields[$key]+set} ]] || fields[$key]=${BASH_REMATCH[2]}
      fi
    done <<<"${content#*$'\n'}"
  fi

  # like rofi-pass, fall back to the entry's file name
  username=${fields[$USER_FIELD]:-${entry##*/}}
}

# Text goes to xdotool on stdin so secrets never appear in a process listing.
type_text() {
  printf '%s' "$1" | xdotool type --clearmodifiers --delay 12 --file -
}

press() {
  xdotool key --clearmodifiers "$1"
}

copy_text() {
  printf '%s' "$1" | xclip -selection clipboard
}

autotype() {
  local words word otp
  read -ra words <<<"${fields[$AUTOTYPE_FIELD]:-$DEFAULT_AUTOTYPE}"

  for word in "${words[@]}"; do
    case $word in
      :tab) press Tab ;;
      :space) press space ;;
      :enter) press Return ;;
      :delay) sleep 1 ;;
      :otp)
        otp=$(pass otp "$entry") || die "No OTP for $entry (is pass-otp installed?)"
        type_text "$otp"
        ;;
      pass) type_text "$password" ;;
      user | "$USER_FIELD") type_text "$username" ;;
      *)
        [[ -n ${fields[$word]+set} ]] || die "$entry: autotype names unknown field '$word'"
        type_text "${fields[$word]}"
        ;;
    esac
  done
}

require_url() {
  [[ -n ${fields[$URL_FIELD]:-} ]] || die "$entry has no '$URL_FIELD' field"
}

help="<b>Enter</b>/<b>Alt+1</b> autotype | <b>Alt+2</b> type user | <b>Alt+3</b> type pass | <b>Alt+4</b> open url
<b>Alt+u</b> copy user | <b>Alt+p</b> copy pass | <b>Alt+l</b> copy url"

[[ -d $store ]] || die "Password store not found: $store"

# rofi exits 0 on Enter, 1 on cancel and 10+N-1 for kb-custom-N.
code=0
entry=$(
  list_entries | rofi -dmenu -i -no-custom -p pass -mesg "$help" \
    -kb-custom-1 'Alt+1' \
    -kb-custom-2 'Alt+2' \
    -kb-custom-3 'Alt+3' \
    -kb-custom-4 'Alt+4' \
    -kb-custom-5 'Alt+u' \
    -kb-custom-6 'Alt+p' \
    -kb-custom-7 'Alt+l'
) || code=$?

case $code in
  0 | 10 | 11 | 12 | 13 | 14 | 15 | 16) ;;
  *) exit 0 ;; # cancelled
esac
[[ -n $entry ]] || exit 0

load_entry

# let focus return to the window rofi (or pinentry) was covering
case $code in
  0 | 10 | 11 | 12) sleep 0.3 ;;
esac

case $code in
  0 | 10) autotype ;;
  11) type_text "$username" ;;
  12) type_text "$password" ;;
  13)
    require_url
    xdg-open "${fields[$URL_FIELD]}"
    ;;
  14)
    copy_text "$username"
    notify "Copied username for $entry"
    ;;
  15)
    # pass clears the clipboard again after PASSWORD_STORE_CLIP_TIME (45s)
    pass show --clip "$entry" >/dev/null || die "Could not copy password for $entry"
    notify "Copied password for $entry (clears in ${PASSWORD_STORE_CLIP_TIME:-45}s)"
    ;;
  16)
    require_url
    copy_text "${fields[$URL_FIELD]}"
    notify "Copied url for $entry"
    ;;
esac

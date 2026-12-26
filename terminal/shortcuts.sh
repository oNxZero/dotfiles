# Prompt and shortcuts. Loaded from ~/.bashrc.d, so your own .bashrc stays as it is
PS1='\n\[\e[38;2;184;192;224m\]\[\e[0m\]  \[\e[34m\]\w\[\e[0m\] ➤ '

alias ls='lsd'
alias ..='cd ..'
alias ...='cd ../..'
alias fastfetch='printf "\033c" && fastfetch'
alias matrix='cmatrix -C white -u 6 -n'
alias pipes='printf "\033c" && pipes -f 30 -t 3 -p 1 -r 1500'

# Makes a video that DaVinci Resolve on Linux can open
resolvefix() {
  if [ -z "$1" ]; then
    echo "Usage: resolvefix <video-file>"
    return 1
  fi

  local in="$1"
  local out="${in%.*}_edit.mov"

  ffmpeg -err_detect ignore_err \
    -fflags +genpts \
    -i "$in" \
    -map 0:v:0 -map 0:a:0 \
    -c:v dnxhd -profile:v dnxhr_lb \
    -pix_fmt yuv422p \
    -vsync cfr -r 60 \
    -c:a pcm_s16le -ar 48000 \
    "$out"
}

#!/bin/bash
# vlab.sh: helper for the Virtualization and Containers lab.
# It installs Docker, makes the practice files, and checks the final challenge.
DIR=~/vlab
IMAGE=public.ecr.aws/docker/library/nginx:alpine
 
install() {
  sudo dnf install -y docker
  sudo systemctl enable --now docker
  sudo usermod -aG docker "$USER"
  # Compose is not in the Amazon Linux 2023 packages, so get it from Docker's own page
  P=/usr/local/lib/docker/cli-plugins; sudo mkdir -p $P
  sudo curl -fsSL -o $P/docker-compose \
    "https://github.com/docker/compose/releases/latest/download/docker-compose-linux-$(uname -m)"
  sudo chmod +x $P/docker-compose
  echo "Docker is installed. Now close BOTH windows and connect again."
}
 
start() {
  mkdir -p "$DIR/page" "$DIR/shop"; cd "$DIR" || exit 1
  docker pull -q $IMAGE > /dev/null && docker tag $IMAGE nginx:alpine ||
    { echo "The image could not be downloaded. Wait a minute, then try again."; exit 1; }
  echo '<h1>Welcome to the team page, version 1</h1>' > page/index.html
  cat > page/Dockerfile <<'END'
FROM nginx:alpine
RUN echo "made by the team" > /about.txt
COPY index.html /usr/share/nginx/html/index.html
END
  echo 'This page comes from web1' > shop/web1.html
  echo 'This page comes from web2' > shop/web2.html
  cat > shop/proxy.conf <<'END'
upstream team { server web1:80; server web2:80; }
server {
  listen 80;
  location / { proxy_pass http://team; proxy_connect_timeout 1s; }
}
END
  cat > shop/compose.yaml <<'END'
services:
  proxy:
    image: nginx:alpine
    ports: ["8080:80"]
    volumes: ["./proxy.conf:/etc/nginx/conf.d/default.conf:ro"]
    depends_on: [web1, web2]
  web1:
    image: nginx:alpine
    volumes: ["./web1.html:/usr/share/nginx/html/index.html:ro"]
  web2:
    image: nginx:alpine
    volumes: ["./web2.html:/usr/share/nginx/html/index.html:ro"]
END
  cat > keeper.sh <<'END'
#!/bin/bash
# keeper.sh: keep three copies of the team page running
wanted=3
while true; do
  running=$(docker ps -q --filter name=copy | wc -l)
  echo "wanted: $wanted   running: $running"
  if [ "$running" -lt "$wanted" ]; then
    docker run -d --rm --name "copy-$RANDOM" webapp:2 > /dev/null
    echo "   started a new copy"
  fi
  sleep 3
done
END
  echo "Ready: the practice files are in $DIR"
}
 
break() {
  docker rm -f teampage teamdb report > /dev/null 2>&1
  docker run -d --name teampage -p 127.0.0.1:8081:80 nginx:alpine > /dev/null
  docker stop teampage > /dev/null
  docker run -d --name teamdb -p 5432:80 nginx:alpine > /dev/null
  docker run -d --name report nginx:alpine sh -c 'while true; do :; done' > /dev/null
  echo "Three containers, three complaints: teampage, teamdb and report."
}
 
say() { if [ "$1" = yes ]; then echo "FIXED     $2"; else echo "NOT YET   $2"; fi; }
look() { docker inspect --format "$2" "$1" 2> /dev/null; }
check() {
  a=no; b=no; c=no
  curl -s -m 3 localhost:8081 > /dev/null && a=yes
  [ "$(look teamdb '{{.State.Running}}')" = true ] &&
    ! docker port teamdb | grep -qE '0\.0\.0\.0|\[::\]' && b=yes
  n=$(look report '{{.HostConfig.NanoCpus}}')
  [ "$(look report '{{.State.Running}}')" = true ] &&
    [ "$n" -gt 0 ] && [ "$n" -le 500000000 ] && c=yes
  say $a "1. The team page answers again."
  say $b "2. teamdb is running, and it is not open to everyone."
  say $c "3. report is running, with half a CPU or less."
}
 
clean() {
  (cd "$DIR/shop" 2> /dev/null && docker compose down > /dev/null 2>&1)
  docker ps -aq | xargs -r docker rm -f > /dev/null
  echo "Clean: all the containers on this server are gone."
}
 
case "$1" in
  install|start|break|check|clean) "$1" ;;
  *) echo "Use: bash vlab.sh install, start, break, check or clean." ;;
esac

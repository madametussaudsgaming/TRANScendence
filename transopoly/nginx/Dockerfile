FROM nginx:1.27-alpine
# self-signed certificate for localhost, so HTTPS works without a real domain
RUN apk add --no-cache openssl && mkdir -p /etc/nginx/ssl && \
    openssl req -x509 -nodes -newkey rsa:2048 -days 365 -subj "/CN=localhost" \
      -keyout /etc/nginx/ssl/key.pem -out /etc/nginx/ssl/cert.pem
COPY transopoly.conf /etc/nginx/conf.d/default.conf
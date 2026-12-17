# syntax=docker/dockerfile:1
FROM nginx:1.25-alpine

# Drop the default site config and ship our own.
RUN rm /etc/nginx/conf.d/default.conf

COPY nginx.conf      /etc/nginx/nginx.conf
COPY static/         /usr/share/nginx/html/

EXPOSE 80

HEALTHCHECK --interval=30s --timeout=3s --retries=3 \
  CMD ["wget", "-qO-", "http://localhost/health"]


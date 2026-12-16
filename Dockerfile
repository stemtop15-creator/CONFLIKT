# Serves the web build of CONFLICT (folder docs/) with nginx.
# Used by Render (Web Service, Docker). Port is taken from $PORT (Render default 10000).
FROM nginx:alpine
ENV PORT=10000
COPY docs/ /usr/share/nginx/html/
RUN printf 'server {\n  listen ${PORT};\n  root /usr/share/nginx/html;\n  index index.html;\n  location / { try_files $uri $uri/ =404; }\n}\n' > /etc/nginx/templates/default.conf.template 2>/dev/null || (mkdir -p /etc/nginx/templates && printf 'server {\n  listen ${PORT};\n  root /usr/share/nginx/html;\n  index index.html;\n  location / { try_files $uri $uri/ =404; }\n}\n' > /etc/nginx/templates/default.conf.template)
EXPOSE 10000

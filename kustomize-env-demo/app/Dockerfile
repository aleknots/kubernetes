FROM nginx:1.27-alpine
ARG APP_VERSION=dev
ENV APP_VERSION=${APP_VERSION}
# O envsubst (gettext) já vem na imagem oficial do nginx: não precisa de apk add,
# e o build funciona mesmo atrás de proxy corporativo.
COPY index.html.tmpl /usr/share/nginx/html/index.html.tmpl
COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh \
  && rm -f /usr/share/nginx/html/index.html
EXPOSE 80
ENTRYPOINT ["/entrypoint.sh"]

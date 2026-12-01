# syntax=docker/dockerfile:1

# ---------- base: PHP + расширения ----------
# pdo, pdo_sqlite и mbstring уже собраны в официальный образ
# (проверка: docker run --rm php:8.4-fpm-alpine php -m), поэтому их не пересобираем.
# Dev-пакеты нужны только на время сборки и в финальный образ не попадают.
FROM php:8.4-fpm-alpine AS base

RUN apk add --no-cache libpng \
    && apk add --no-cache --virtual .build-deps libpng-dev \
    && docker-php-ext-install -j"$(nproc)" pdo_mysql exif pcntl bcmath gd \
    && apk del .build-deps

# ---------- vendor: composer-зависимости ----------
FROM base AS vendor
ENV COMPOSER_ALLOW_SUPERUSER=1
RUN apk add --no-cache unzip
COPY --from=composer:2 /usr/bin/composer /usr/bin/composer
WORKDIR /app
COPY composer.json composer.lock ./
RUN composer install --no-dev --no-scripts --no-autoloader --no-progress --prefer-dist
COPY . .
RUN composer dump-autoload --optimize

FROM node:24-alpine AS frontend
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --no-audit --no-fund


COPY app ./app
COPY vite.config.* postcss.config.* tailwind.config.* tsconfig*.json jsconfig*.json ./
COPY resources ./resources
COPY public ./public
RUN npm run build

# ---------- final ----------
FROM base
WORKDIR /var/www/html

COPY . .
COPY --from=vendor /app/vendor ./vendor
COPY --from=frontend /app/public/build ./public/build

RUN chown -R www-data:www-data /var/www/html/storage /var/www/html/bootstrap/cache

USER www-data

EXPOSE 9000
CMD ["php-fpm"]

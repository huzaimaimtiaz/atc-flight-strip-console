# Apache + PHP 8.2 web server with the application code baked into the image.
FROM php:8.2-apache

# PDO MySQL driver for the database integration.
RUN docker-php-ext-install pdo pdo_mysql \
 && a2enmod rewrite

# Application code is copied into the image at build time.
COPY app/ /var/www/html/

# Home page delay in seconds (Assignment 4, Part-III).
COPY RESPONSE_DELAY /var/www/RESPONSE_DELAY

RUN chown -R www-data:www-data /var/www/html

EXPOSE 80

CMD ["apache2-foreground"]

# nginx, serving one web page. The pillar value hello_web:docroot overrides where the page goes.
{% set docroot = salt['pillar.get']('hello_web:docroot', '/var/www/example') %}
# what the web page says it runs on; each tutorial sets it in its pillar/
{% set title = salt['pillar.get']('hello_web:title', 'HyperKit') %}
{% set note = salt['pillar.get']('hello_web:note', 'provisioned by Salt') %}

nginx:
  pkg.installed:
    # common_base refreshes the package lists
    - refresh: false

{{ docroot }}:
  file.directory:
    - mode: "0755"
    - require:
      - pkg: nginx

{{ docroot }}/index.html:
  file.managed:
    - source: salt://hello_web/templates/index.html.jinja
    - template: jinja
    - context:
        title: "{{ title }}"
        note: "{{ note }}"
    - mode: "0644"
    - require:
      - file: {{ docroot }}

/etc/nginx/sites-available/example:
  file.managed:
    - source: salt://hello_web/templates/nginx.conf.jinja
    - template: jinja
    - context:
        docroot: {{ docroot }}
    - mode: "0644"
    - require:
      - pkg: nginx

/etc/nginx/sites-enabled/example:
  file.symlink:
    - target: /etc/nginx/sites-available/example
    - require:
      - pkg: nginx

/etc/nginx/sites-enabled/default:
  file.absent:
    - require:
      - pkg: nginx

# a change to the config reloads nginx rather than restarting it
nginx service:
  service.running:
    - name: nginx
    - enable: true
    - reload: true
    - require:
      - pkg: nginx
    - watch:
      - file: /etc/nginx/sites-available/example
      - file: /etc/nginx/sites-enabled/example
      - file: /etc/nginx/sites-enabled/default

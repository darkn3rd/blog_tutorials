# nginx, serving one web page. map.jinja gathers the settings from defaults.yaml,
# osfamilymap.yaml and the pillar.
{% from "hello_web/map.jinja" import hello_web with context %}

hello_web-package:
  pkg.installed:
    - name: {{ hello_web.package | yaml_dquote }}
    # leave refreshing the package lists to another state, such as common_base
    - refresh: false

hello_web-docroot:
  file.directory:
    - name: {{ hello_web.docroot | yaml_dquote }}
    - mode: "0755"
    - require:
      - pkg: hello_web-package

hello_web-page:
  file.managed:
    - name: {{ (hello_web.docroot ~ '/index.html') | yaml_dquote }}
    - source: salt://hello_web/templates/index.html.jinja
    - template: jinja
    - context:
        title: {{ hello_web.title | yaml_dquote }}
        note: {{ hello_web.note | yaml_dquote }}
    - mode: "0644"
    - require:
      - file: hello_web-docroot

# The config, and what turns it on. Each one is checked before nginx starts, and a change
# reloads nginx rather than restarting it.
hello_web-config:
  file.managed:
    - name: {{ hello_web.config | yaml_dquote }}
    - source: salt://hello_web/templates/nginx.conf.jinja
    - template: jinja
    - context:
        docroot: {{ hello_web.docroot | yaml_dquote }}
    - mode: "0644"
    - require:
      - pkg: hello_web-package
    - require_in:
      - cmd: hello_web-config-check
    - watch_in:
      - service: hello_web-service
{% if hello_web.config_link %}

hello_web-config-link:
  file.symlink:
    - name: {{ hello_web.config_link | yaml_dquote }}
    - target: {{ hello_web.config | yaml_dquote }}
    - require:
      - pkg: hello_web-package
    - require_in:
      - cmd: hello_web-config-check
    - watch_in:
      - service: hello_web-service
{% endif %}
{% if hello_web.remove %}

hello_web-remove:
  file.absent:
    - names:
{%- for path in hello_web.remove %}
      - {{ path | yaml_dquote }}
{%- endfor %}
    - require:
      - pkg: hello_web-package
    - require_in:
      - cmd: hello_web-config-check
    - watch_in:
      - service: hello_web-service
{% endif %}

# A rejected config fails the reload only once: on the next run the files already match, so
# nothing reloads the service. Check it on every run. The command runs only when the same check
# in unless fails, so a good config reports no change.
hello_web-config-check:
  cmd.run:
    - name: nginx -t
    - unless: nginx -t

hello_web-service:
  service.running:
    - name: {{ hello_web.service | yaml_dquote }}
    - enable: true
    - reload: true
    - require:
      - pkg: hello_web-package
      - cmd: hello_web-config-check

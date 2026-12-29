PREFIX ?= /usr
BINDIR ?= $(PREFIX)/bin
UNITDIR ?= $(PREFIX)/lib/systemd/system
SYSCONFDIR ?= /etc

NAME = wireguard-endpoint-log

all:

install:
	install -d "$(DESTDIR)$(BINDIR)" "$(DESTDIR)$(UNITDIR)" "$(DESTDIR)$(SYSCONFDIR)"
	install -m755 $(NAME) "$(DESTDIR)$(BINDIR)/$(NAME)"
	sed -e 's|@BINDIR@|$(BINDIR)|' -e 's|@SYSCONFDIR@|$(SYSCONFDIR)|' init/$(NAME).service.in > "$(DESTDIR)$(UNITDIR)/$(NAME).service"
	chmod 644 "$(DESTDIR)$(UNITDIR)/$(NAME).service"
	[ -e "$(DESTDIR)$(SYSCONFDIR)/$(NAME).conf" ] || install -m644 $(NAME).conf "$(DESTDIR)$(SYSCONFDIR)/$(NAME).conf"

uninstall:
	rm -f "$(DESTDIR)$(BINDIR)/$(NAME)" "$(DESTDIR)$(UNITDIR)/$(NAME).service"

.PHONY: all install uninstall

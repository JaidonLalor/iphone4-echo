# Builds an iOS 4.2 armv7 app with clang and the linker in ../toolchain.
# make          build the .deb
# make install  copy it to the phone over USB and install (needs: iproxy -s 127.0.0.1 2222:22)
# make icon     redraw the home screen icon

TOOLCHAIN := $(abspath ../toolchain)
SDK       := $(TOOLCHAIN)/sdks/iPhoneOS4.2.6.sdk
APP       := build/root/Applications/Echo.app
DEB       := build/echo.deb
SSH       := ssh -p 2222 -o BatchMode=yes -o HostKeyAlgorithms=+ssh-rsa -o LogLevel=ERROR root@localhost

CFLAGS  := -target armv7-apple-ios4.2 -isysroot $(SDK) -Os -Wall -fno-objc-arc -Wno-deprecated-declarations
LDFLAGS := --ld-path=$(TOOLCHAIN)/bin/arm-apple-darwin11-ld -framework UIKit -framework Foundation -framework CoreGraphics \
           -framework QuartzCore -framework ImageIO -framework AVFoundation -framework CoreMedia

.PHONY: all install icon clean

all: $(DEB)

$(DEB): $(wildcard src/*.m src/*.h) $(wildcard resources/* resources/fonts/*) Makefile
	rm -rf build
	mkdir -p $(APP) build/root/DEBIAN
	clang $(CFLAGS) $(LDFLAGS) $(wildcard src/*.m) -o $(APP)/Echo
	ldid -S $(APP)/Echo
	cp resources/Info.plist resources/*.png resources/fonts/*.otf resources/fonts/*.ttf $(APP)/
	cp resources/control build/root/DEBIAN/
	COPYFILE_DISABLE=1 dpkg-deb --root-owner-group -Zgzip -z1 -b build/root $(DEB)

# Closes the old version too: if iOS kills it instead, its launchd job can linger and block the new one.
install: $(DEB)
	$(SSH) 'cat > /var/root/echo.deb && dpkg -i /var/root/echo.deb && rm /var/root/echo.deb && su mobile -c uicache; for job in $$(launchctl list | grep local.echo); do case $$job in UIKit*) launchctl remove "$$job";; esac; done' < $(DEB)

icon:
	tools/make_icon.sh

clean:
	rm -rf build

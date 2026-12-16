package main

import (
	"bytes"
	"fmt"
	"os"
	"os/signal"
	"syscall"
	"time"
	"unsafe"
)

const flag = "/data/local/tmp/phone-s8-receiver.lease"

var fd int

func ioctl(op uintptr, b []byte) {
	_, _, e := syscall.Syscall(syscall.SYS_IOCTL, uintptr(fd), 0xc0005500|uintptr(len(b))<<16|op, uintptr(unsafe.Pointer(&b[0])))
	if e != 0 {
		panic(e)
	}
}
func main() {
	var err error
	fd, err = syscall.Open("/dev/snd/controlC0", syscall.O_RDWR, 0)
	if err != nil {
		panic(err)
	}
	defer syscall.Close(fd)
	var info [272]byte
	info[4] = 2
	copy(info[16:], "HPOUT3 Digital Switch")
	ioctl(0x11, info[:])
	count := int(info[72])
	fmt.Println("id", info[:4], "type", info[64], "count", count)
	if info[64] != 1 || count < 1 || count > 2 {
		return
	}
	var value [1224]byte
	copy(value[:64], info[:64])
	read := func() (v [2]byte) {
		ioctl(0x12, value[:])
		for i := 0; i < count; i++ {
			v[i] = value[72+i*8]
		}
		return
	}
	write := func(v [2]byte) {
		for i := 0; i < count; i++ {
			value[72+i*8] = v[i]
		}
		ioctl(0x13, value[:])
		if read() != v {
			panic("receiver state mismatch")
		}
	}
	original := read()
	fmt.Println("initial", original)
	if len(os.Args) != 2 || os.Args[1] != "serve" {
		return
	}
	var zero [2]byte
	owned := false
	lock, err := os.OpenFile("/data/adb/phone_s8_receiver.lock", os.O_CREATE|os.O_RDWR, 0600)
	if err != nil {
		panic(err)
	}
	defer lock.Close()
	if syscall.Flock(int(lock.Fd()), syscall.LOCK_EX|syscall.LOCK_NB) != nil {
		return
	}
	boot, err := os.ReadFile("/proc/sys/kernel/random/boot_id")
	if err != nil || len(boot) < 36 {
		return
	}
	if b, err := os.ReadFile("saved"); err == nil && len(b) == len(boot)+2 && bytes.Equal(b[2:], boot) && b[0] <= 1 && b[1] <= 1 {
		original = [2]byte{b[0], b[1]}
		owned = true
	}

	restore := func() {
		if owned {
			if read() == zero {
				write(original)
			}
			os.Remove("saved")
			owned = false
		}
	}
	defer restore()
	stop := make(chan os.Signal, 1)
	signal.Notify(stop, syscall.SIGHUP, syscall.SIGTERM, syscall.SIGINT)
	wake := make(chan struct{}, 1)
	// The helper atomically renames a file every 400 ms. Sleep between calls.
	if in, e := syscall.InotifyInit1(syscall.IN_CLOEXEC); e == nil {
		if _, e = syscall.InotifyAddWatch(in, "/data/local/tmp", syscall.IN_MOVED_TO|syscall.IN_DELETE); e == nil {
			go func() {
				var buf [4096]byte
				for {
					n, e := syscall.Read(in, buf[:])
					if e != nil {
						if e == syscall.EINTR {
							continue
						}
						return
					}
					if bytes.Contains(buf[:n], []byte("phone-s8-receiver.lease")) {
						select {
						case wake <- struct{}{}:
						default:
						}
					}
				}
			}()
		} else {
			panic(e)
		}
	} else {
		panic(e)
	}
	for {
		delay := 5 * time.Second
		if owned {
			delay = 100 * time.Millisecond
		}

		if _, e := os.Stat("disable"); e == nil {
			return
		}
		if _, e := os.Stat("remove"); e == nil {
			return
		}

		select {
		case <-stop:
			return
		case <-wake:
		case <-time.After(delay):
		}
		s, e := os.Lstat(flag)
		if e != nil || !s.Mode().IsRegular() || s.Sys().(*syscall.Stat_t).Uid != 2000 || time.Since(s.ModTime()) < 0 || time.Since(s.ModTime()) > 2*time.Second {
			restore()
			continue
		}
		if v := read(); v != zero {
			if err := os.WriteFile("pending", append(v[:], boot...), 0600); err != nil {
				return
			}
			if err := os.Rename("pending", "saved"); err != nil {
				return
			}
			original = v
			owned = true
			write(zero)
		}
	}
}

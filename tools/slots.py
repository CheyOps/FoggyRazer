# Print the state of both boot slots. Run on the Edge: read-only.
import struct
d=open('/dev/sde','rb').read(4096*8); h=d[4096:4096+92]; e,n,s=struct.unpack('<QII',h[72:88])
for k in range(n):
    x=d[e*4096+k*s:e*4096+(k+1)*s]; nm=x[56:128].decode('utf-16le').rstrip('\0'); a,=struct.unpack('<Q',x[48:56])
    if nm in('boot_a','boot_b'): print(nm,hex(a),'prio',a>>48&3,'active',a>>50&1,'retry',a>>51&7,'ok',a>>54&1,'unbootable',a>>55&1)

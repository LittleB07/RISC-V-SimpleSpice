"""Basys3 wire protocol: CRC-16/CCITT-FALSE over payload, uint32 and CRC little-endian."""
import binascii
import re
import struct
import time

BAUD = 115200
MAGIC = 0x53504345
RESPONSE_SIZE = 88

class BoardError(RuntimeError):
    def __init__(self, message, trace):
        super().__init__(message)
        self.trace = trace

def checksum(payload):
    return binascii.crc_hqx(payload, 0xffff)

def request_frame(nonce, raw):
    payload = struct.pack('<14I', nonce, *(int(word, 16) for word in raw))
    return b'\xaa\x55' + payload + struct.pack('<H', checksum(payload))

def validate_reply(packet, nonce, trace):
    trace['rx'] = packet.hex(' ')
    if len(packet) != RESPONSE_SIZE:
        raise BoardError(f'串口接收超时，收到 {len(packet)} / {RESPONSE_SIZE} 字节。请检查板卡供电、位流和 BTNC 状态。', trace)
    if packet[:2] != b'\x55\xaa':
        raise BoardError('响应帧头无效', trace)
    crc, = struct.unpack_from('<H', packet, 86)
    trace.update(rx_crc=f'{crc:04X}', expected_crc=f'{checksum(packet[2:86]):04X}')
    trace['crc_ok'] = crc == checksum(packet[2:86])
    if not trace['crc_ok']:
        raise BoardError('响应 CRC 校验失败', trace)
    cycles, *words = struct.unpack('<21I', packet[2:86])
    status, magic, sig = words[0], words[18], words[19]
    expected = nonce ^ status ^ words[14] ^ words[16] ^ words[17] ^ MAGIC
    trace.update(signature=f'{sig:08X}', expected=f'{expected:08X}', signature_ok=sig==expected)
    if sig != expected:
        raise BoardError('CPU 签名与本次请求不符', trace)
    if magic != MAGIC or status > 2 or not 0 < cycles <= 50000:
        raise BoardError('板卡返回的魔数、工作区或周期数无效', trace)
    return cycles, [f'{word:08x}' for word in words]

def serial_tools():
    try:
        import serial
        from serial.tools import list_ports
    except ImportError as e:
        raise RuntimeError('请在运行服务的 Python 环境中执行 python -m pip install pyserial==3.5，然后刷新串口。') from e
    return serial, list_ports

def ports():
    _, listing = serial_tools()
    return [dict(port=p.device, description=p.description) for p in listing.comports()
            if re.fullmatch(r'COM[1-9]\d*', p.device, re.I)]

def transact(port, nonce, raw):
    if not isinstance(port, str) or not re.fullmatch(r'COM[1-9]\d*', port, re.I):
        raise ValueError('请选择 Windows COM 串口')
    serial, _ = serial_tools()
    packet = request_frame(nonce, raw)
    trace = dict(port=port, baud=BAUD, nonce=f'{nonce:08X}', tx='', rx='',
                 tx_crc=f'{int.from_bytes(packet[-2:], "little"):04X}')
    start = time.monotonic()
    try:
        # Windows opens COM devices exclusively. One bounded read covers the full reply.
        with serial.Serial(port, BAUD, bytesize=8, parity='N', stopbits=1,
                           timeout=2, write_timeout=1) as connection:
            connection.reset_input_buffer()
            sent = connection.write(packet)
            trace['tx'] = packet[:sent].hex(' ')
            if sent != len(packet):
                raise BoardError('串口发送不完整', trace)
            reply = connection.read(RESPONSE_SIZE)
        cycles, out = validate_reply(reply, nonce, trace)
    except serial.SerialException as e:
        raise BoardError(f'{port} 串口通信失败：{e}', trace) from e
    finally:
        trace['milliseconds'] = (time.monotonic()-start)*1000
    return cycles, out, trace

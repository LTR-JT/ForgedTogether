from pathlib import Path
import sys
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT.parent/'GitHub/BladesongModFramework/Tools'))
from msvc import build
build(ROOT/'NativeSource/transport.cpp',ROOT/'Source/ForgedTogether/Scripts/forged-together-transport.dll',ROOT/'Build/transport',compiler_flags=['/std:c++17','/EHsc'])

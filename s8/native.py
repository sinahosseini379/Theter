import pathlib,re
root=pathlib.Path('arm/SourceTmp')
for f in root.rglob('*.swift'):
 s=f.read_text().replace('@State ', '@TetherState ')
 if '@Observable' in s:
  name='Router' if 'class Router {' in s else 'AppModel'
  s=s.replace('@MainActor @Observable','@MainActor').replace('final class '+name+' {','final class '+name+': Observable {\n    private let registrar = ObservationRegistrar()')
  def sub(m):
   if m.start()<s.index('final class '+name+':'):return m[0]
   prefix,k,typ,init,obs=m.groups()
   if not typ and not init:return m[0]
   typ=typ or ': Bool'
   return f'''    private var backing_{k}{typ}{init or ''}{obs or ''}
    {prefix or ''}var {k}{typ} {{
        get {{ registrar.access(self, keyPath: \\.{k}); return backing_{k} }}
        set {{ registrar.withMutation(of: self, keyPath: \\.{k}) {{ backing_{k} = newValue }} }}
    }}'''
  s=re.sub(r'^    (private(?:\(set\))? )?var (\w+)(: [^=\n{]+?)?( = [^\n{]+?)?( \{ didSet .*)?$',sub,s,flags=re.M)
  s=s.replace('@ObservationIgnored ','').replace('        data = AppModel.demoMode','        backing_data = AppModel.demoMode')
 f.write_text(s)
(root/'StateCompat.swift').write_text('import SwiftUI\ntypealias TetherState<Value> = SwiftUI.State<Value>\n')

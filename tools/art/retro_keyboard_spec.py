"""Original 104-key ANSI layout, normalised in metres; chunky multimedia case is generated separately."""
def keys():
    out=[];u=.0185;x0=-.220;z0=.181;pitch=.021
    rows=[[("`",1)]+[(str(i),1) for i in [1,2,3,4,5,6,7,8,9,0]]+[("-",1),("=",1),("Backspace",2)],
          [("Tab",1.5)]+[(k,1) for k in "QWERTYUIOP"]+[("[",1),("]",1),("\\",1.5)],
          [("Caps",1.75)]+[(k,1) for k in "ASDFGHJKL"]+[(";",1),("'",1),("Enter",2.25)],
          [("Shift",2.25)]+[(k,1) for k in "ZXCVBNM"]+[(",",1),(".",1),("/",1),("Shift",2.75)],
          [("Ctrl",1.25),("Win",1.25),("Alt",1.25),("",6.25),("Alt",1.25),("Win",1.25),("Menu",1.25),("Ctrl",1.25)]]
    for row,spec in enumerate(rows):
        x=x0
        for label,width in spec:
            out.append((label,x+width*u/2,z0+row*pitch,width*u-.0026,.0175));x+=width*u
    out.append(("Esc",x0+u/2,.147,u-.0026,.014))
    for i in range(12):out.append(("F"+str(i+1),x0+.049+i*.0175+(i//4)*.006,.147,.0145,.014))
    for i,label in enumerate(["PrtSc","Scroll","Pause"]):out.append((label,.086+i*u,.147,u-.0026,.014))
    for row,labels in enumerate([["Ins","Home","PgUp"],["Del","End","PgDn"]]):
        for col,label in enumerate(labels):out.append((label,.086+col*u,z0+row*pitch,u-.0026,.0175))
    for label,col,row in [("↑",1,3),("←",0,4),("↓",1,4),("→",2,4)]:out.append((label,.086+col*u,z0+row*pitch,u-.0026,.0175))
    for row,labels in enumerate([["Num","/","*","-"],["7","8","9"],["4","5","6"],["1","2","3"]]):
        for col,label in enumerate(labels):out.append((label,.163+col*u,z0+row*pitch,u-.0026,.0175))
    for label,col,row,width,depth in [("+",3,1,1,2),("Enter",3,3,1,2),("0",.5,4,2,1),(".",2,4,1,1)]:
        out.append((label,.163+col*u,z0+row*pitch+(depth-1)*pitch/2,width*u-.0026,depth*pitch-.0035))
    assert len(out)==104,len(out)
    return out

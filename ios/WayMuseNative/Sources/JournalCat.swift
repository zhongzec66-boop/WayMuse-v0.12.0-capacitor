import SwiftUI

struct JournalCat: View {
    var body: some View {
        Canvas { canvas, size in
            let scale = min(size.width,size.height) / 40
            canvas.scaleBy(x:scale,y:scale)
            var face = Path()
            face.move(to:CGPoint(x:6,y:18))
            face.addQuadCurve(to:CGPoint(x:7,y:6),control:CGPoint(x:4,y:9))
            face.addLine(to:CGPoint(x:15,y:12))
            face.addQuadCurve(to:CGPoint(x:25,y:12),control:CGPoint(x:20,y:10))
            face.addLine(to:CGPoint(x:33,y:6))
            face.addQuadCurve(to:CGPoint(x:34,y:21),control:CGPoint(x:36,y:11))
            face.addQuadCurve(to:CGPoint(x:20,y:35),control:CGPoint(x:35,y:35))
            face.addQuadCurve(to:CGPoint(x:6,y:18),control:CGPoint(x:4,y:35))
            face.closeSubpath()
            canvas.fill(face,with:.color(.white))
            canvas.stroke(face,with:.color(wayGreen.opacity(0.65)),lineWidth:1.5)
            for x in [12,25] { canvas.fill(Path(ellipseIn:CGRect(x:x,y:21,width:3,height:3)),with:.color(wayGreen)) }
            canvas.fill(Path(ellipseIn:CGRect(x:18,y:26,width:4,height:2)),with:.color(wayGreen))
            canvas.fill(Path(ellipseIn:CGRect(x:16,y:8,width:10,height:5)),with:.color(wayGreen.opacity(0.25)))
        }.accessibilityHidden(true)
    }
}

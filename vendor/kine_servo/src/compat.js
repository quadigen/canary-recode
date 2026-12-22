(function(){
    if(window.__kineRangeShim)return;
    window.__kineRangeShim=true;
    var RP=Range.prototype,measure=null,font="",fontElement=null;
    function context(){
        if(!measure)measure=document.createElement("canvas").getContext("2d");
        return measure;
    }
    function setFont(element){
        if(element===fontElement)return;
        var style=getComputedStyle(element);
        var next=style.fontStyle+" "+style.fontWeight+" "+style.fontSize+" "+style.fontFamily;
        if(next!==font){font=next;context().font=next;}
        fontElement=element;
    }
    function width(text){
        return text.length?context().measureText(text).width:0;
    }
    function textBox(node){
        var element=node.parentNode;
        if(!element||element.nodeType!==1||element.childNodes.length!==1)return null;
        var rect=element.getBoundingClientRect();
        setFont(element);
        var total=width(node.data);
        return {rect:rect,scale:total>0?rect.width/total:0,length:node.data.length};
    }
    function offsetX(node,box,offset){
        if(offset<=0)return box.rect.left;
        if(offset>=box.length)return box.rect.right;
        if(box.scale===0)return box.rect.left+box.rect.width*offset/box.length;
        return box.rect.left+width(node.data.slice(0,offset))*box.scale;
    }
    function textRect(node,start,end){
        var box=textBox(node);
        if(!box)return null;
        var left=offsetX(node,box,start),right=offsetX(node,box,end);
        return new DOMRect(left,box.rect.top,Math.max(0,right-left),box.rect.height);
    }
    function rects(range){
        var start=range.startContainer,end=range.endContainer,out=[];
        if(start.nodeType===3&&start===end){
            var single=textRect(start,range.startOffset,range.endOffset);
            return single?[single]:[];
        }
        var root=range.commonAncestorContainer;
        if(root.nodeType===3)root=root.parentNode;
        var walker=document.createTreeWalker(root,NodeFilter.SHOW_TEXT),node;
        while((node=walker.nextNode())){
            if(!range.intersectsNode(node))continue;
            var from=node===start?range.startOffset:0,to=node===end?range.endOffset:node.data.length;
            if(to<from)continue;
            var rect=textRect(node,from,to);
            if(rect)out.push(rect);
        }
        if(!out.length&&start.nodeType===1&&start===end){
            for(var i=range.startOffset;i<range.endOffset&&i<start.childNodes.length;i++){
                var child=start.childNodes[i];
                if(child.nodeType===1){
                    var list=child.getClientRects();
                    for(var j=0;j<list.length;j++)out.push(list[j]);
                }
            }
        }
        return out;
    }
    RP.getClientRects=function(){return rects(this);};
    RP.getBoundingClientRect=function(){
        var list=rects(this),left=Infinity,top=Infinity,right=-Infinity,bottom=-Infinity;
        for(var i=0;i<list.length;i++){
            var r=list[i];
            if(r.width===0&&r.height===0)continue;
            left=Math.min(left,r.left);top=Math.min(top,r.top);right=Math.max(right,r.right);bottom=Math.max(bottom,r.bottom);
        }
        if(left===Infinity)return list.length?list[0]:new DOMRect(0,0,0,0);
        return new DOMRect(left,top,right-left,bottom-top);
    };
    function textAt(element,x){
        if(element.childNodes.length===1&&element.firstChild.nodeType===3)return element.firstChild;
        var children=element.children,best=null,distance=Infinity;
        for(var i=0;i<children.length;i++){
            var child=children[i];
            if(child.childNodes.length!==1||child.firstChild.nodeType!==3)continue;
            var r=child.getBoundingClientRect();
            var d=x<r.left?r.left-x:x>r.right?x-r.right:0;
            if(d<distance){distance=d;best=child.firstChild;}
        }
        return best;
    }
    function caretRange(x,y){
        var element=document.elementFromPoint(x,y);
        if(!element)return null;
        var range=document.createRange();
        var node=textAt(element,x);
        if(!node){range.setStart(element,0);range.collapse(true);return range;}
        var box=textBox(node);
        var offset=0;
        if(box){
            var text=node.data,previous=box.rect.left,distance=Math.abs(x-previous);
            var advance=0;
            for(var i=1;i<=text.length;i++){
                advance+=width(text.charAt(i-1));
                var at=box.rect.left+advance*(box.scale||1);
                var d=Math.abs(x-at);
                if(d<distance){distance=d;offset=i;}
                if(at>x)break;
            }
        }
        range.setStart(node,offset);
        range.collapse(true);
        return range;
    }
    if(typeof document.caretRangeFromPoint!=="function"){
        Document.prototype.caretRangeFromPoint=function(x,y){return caretRange(x,y);};
    }
})();
(function(){
    if(window.__kineClipboardShim||typeof DataTransfer==="undefined")return;
    window.__kineClipboardShim=true;
    var setData=DataTransfer.prototype.setData;
    DataTransfer.prototype.setData=function(type,value){
        var kind=String(type).toLowerCase();
        if(kind!=="text/plain"&&kind!=="text")return;
        return setData.call(this,type,value);
    };
})();
(function(){
    if(window.__kineCanvasShim||typeof HTMLCanvasElement==="undefined")return;
    window.__kineCanvasShim=true;
    var getContext=HTMLCanvasElement.prototype.getContext;
    var created=new WeakSet();
    HTMLCanvasElement.prototype.getContext=function(type,options){
        if(created.has(this)||(this.width>0&&this.height>0)){
            created.add(this);
            return getContext.call(this,type,options);
        }
        var width=this.width,height=this.height;
        this.width=Math.max(width,1);
        this.height=Math.max(height,1);
        var context=getContext.call(this,type,options);
        created.add(this);
        this.width=width;
        this.height=height;
        return context;
    };
})();

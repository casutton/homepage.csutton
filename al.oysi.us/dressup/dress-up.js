var baseImg;

// nb in the order that they should be drawn
var clothes = ['shoes', 'pants', 'shirt', 'hair', 'beard'];
var capmap = {
    "dummy": 3,
    "beard": 5,
    "hair": 4,
    "pants": 4,
    "shirt": 4,
    "shoes": 6
};

var yoff = {
    "hair": 0,
    "beard": 0,
    "shirt": 50,
    "pants": 103,
    "shoes": 150
}    

var urlmap;
var imgmap;
var idxmap;

function get_drawer (spec) {
    return $(spec)[0].getContext('2d');
}

function redraw_doll ()
{
    ctx = get_drawer ('#drawer');
    ctx.drawImage (baseImg, 0, 0);
    for (i = 0; i < clothes.length; i++) {
	name = clothes[i];
	img = imgmap[name][idxmap[name]];
	ctx.drawImage(img, 0, yoff[name]);
    }
    var url = $('#drawer')[0].toDataURL();
    $('#doll').attr ('src', url);
}

function redraw_item (obj, url) {
    $(obj).find('img').attr ('src', url);
}

function do_increment (obj, offset) {
    var name = obj.id;    
    var i = idxmap[name] + offset;
    while (i < 0) { i = i + capmap[name]; }
    i = i % capmap[name];
    idxmap[name] = i;
    redraw_item (obj, urlmap[name][i]);
    redraw_doll();
}

function randomize () {
    for (i = 0; i < clothes.length; i++) {
	name = clothes[i];
	cap = capmap[name];
	ci = Math.floor(Math.random()*cap);
	idxmap[name] = ci;
	redraw_item ($("#"+name), urlmap[name][ci]);	
    }
    redraw_doll();
}

function create_urls (pattern, n)
{
    var arr = new Array();
    for (var i = 1; i <= n; i++) {
	arr[i-1] = pattern+i+".gif";
    }
    return arr;
}

function load_imgs (urlarr) 
{
    var arr = new Array();
    for (var i = 0; i < urlarr.length; i++) {
	arr[i] = new Image();
	arr[i].src = urlarr[i];
	$(arr[i]).load(function (evt) { redraw_doll() });
    }
    return arr;
}

function setup_images () 
{
    urlmap = {
	"dummy": create_urls ("images/dummy", capmap["dummy"]),
	"beard": create_urls ("images/beard", capmap["beard"]),
	"hair": create_urls ("images/hair", capmap["hair"]),
	"pants": create_urls ("images/pants", capmap["pants"]),
	"shirt": create_urls ("images/shirt", capmap["shirt"]),
	"shoes": create_urls ("images/shoe", capmap["shoes"])
    };

    idxmap = {
	"dummy": 0,
	"beard": 0,
	"hair": 0,
	"pants": 0,
	"shirt": 0,
	"shoes": 0
    };

    imgmap = {};
    for (var key in urlmap) {
	imgmap[key] = load_imgs (urlmap[key]);
    }

    baseImg = new Image();
    baseImg.src = 'images/base.gif';
}

$(document).ready(function () {
    setup_images ();
    $('#dummy').click (function (evt) { do_increment (this, 1); })
    $('input.prev').click (function (evt) {
	do_increment($(this).parent()[0], -1);
    });
    $('input.next').click (function (evt) {
	do_increment($(this).parent()[0], 1);
    });
    $('#random').click (function (evt) { randomize(); });
    $(baseImg).load(function (evt) { redraw_doll(); })
});
